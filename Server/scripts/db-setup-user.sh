#!/bin/bash
set -e

# Database User Permission Setup Script for AuthKit Server
# Usage: ./scripts/db-setup-user.sh <environment>
# Example: ./scripts/db-setup-user.sh staging
#
# This script automates granting PostgreSQL permissions to the application user.
# It retrieves connection details from 1Password and runs the necessary SQL commands
# using the doadmin superuser account.
#
# DigitalOcean Managed PostgreSQL requires explicit permission grants because
# newly created users have 'normal' role which lacks CREATE permissions needed
# for database migrations.

ENVIRONMENT=${1:-staging}
OP_VAULT=${OP_VAULT:-AuthKit}
OP_ITEM="authkit-${ENVIRONMENT}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }

echo ""
log_info "Database Permission Setup for AuthKit"
log_info "======================================"
echo "Environment: $ENVIRONMENT"
echo ""

# Check prerequisites
log_step "Checking prerequisites..."

if ! command -v op &> /dev/null; then
    log_error "1Password CLI not found. Install with: brew install 1password-cli"
    exit 1
fi

if ! command -v psql &> /dev/null; then
    log_error "PostgreSQL client (psql) not found."
    echo "Install with: brew install postgresql"
    echo "Or on Ubuntu: apt-get install postgresql-client"
    exit 1
fi

# Verify 1Password authentication
if ! op account get &> /dev/null; then
    log_error "1Password CLI not authenticated. Run: eval \$(op signin)"
    exit 1
fi

log_info "Prerequisites verified"

# Retrieve database connection info from 1Password
log_step "Retrieving database connection from 1Password..."

DATABASE_URL=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DATABASE_URL 2>/dev/null || true)

if [ -z "$DATABASE_URL" ]; then
    log_error "DATABASE_URL not found in 1Password item '$OP_ITEM'"
    echo ""
    echo "Make sure the 1Password item exists and contains DATABASE_URL."
    echo "You can check with: op item get $OP_ITEM --vault $OP_VAULT"
    exit 1
fi

log_info "Database URL retrieved"

# Parse DATABASE_URL to extract components
# Format: postgresql://username:password@host:port/database?sslmode=require
# We need to use this to connect as doadmin

# Extract host from DATABASE_URL
DB_HOST=$(echo "$DATABASE_URL" | sed -E 's|.*@([^:]+):.*|\1|')
DB_PORT=$(echo "$DATABASE_URL" | sed -E 's|.*:([0-9]+)/.*|\1|')
DB_NAME=$(echo "$DATABASE_URL" | sed -E 's|.*/([^?]+).*|\1|')
DB_USER=$(echo "$DATABASE_URL" | sed -E 's|.*://([^:]+):.*|\1|')

log_info "Database host: $DB_HOST"
log_info "Database port: $DB_PORT"
log_info "Database name: $DB_NAME"
log_info "Database user: $DB_USER"
echo ""

# Check if using doadmin or custom user
if [ "$DB_USER" = "doadmin" ]; then
    log_warn "Using doadmin user directly - no additional permissions needed"
    log_info "The doadmin user has full superuser privileges."
    echo ""
    echo "If you want to create a separate application user with limited permissions,"
    echo "use the --create-user flag:"
    echo ""
    echo "  $0 $ENVIRONMENT --create-user authkit_app"
    echo ""
    exit 0
fi

# Create application user if --create-user flag is provided
if [ "$2" = "--create-user" ] && [ -n "$3" ]; then
    APP_USER=$3
    log_step "Creating application user: $APP_USER"

    # Generate a secure random password
    APP_PASSWORD=$(openssl rand -base64 24 | tr -dc 'a-zA-Z0-9' | head -c 32)

    # Get doadmin password from DigitalOcean dashboard or 1Password
    # For this script, we'll assume DATABASE_URL is for doadmin

    SQL_CREATE_USER="
    -- Create application user if not exists
    DO \$\$
    BEGIN
        IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${APP_USER}') THEN
            CREATE USER ${APP_USER} WITH PASSWORD '${APP_PASSWORD}';
        END IF;
    END
    \$\$;

    -- Grant connection permission
    GRANT CONNECT ON DATABASE ${DB_NAME} TO ${APP_USER};

    -- Grant schema permissions
    GRANT USAGE ON SCHEMA public TO ${APP_USER};
    GRANT CREATE ON SCHEMA public TO ${APP_USER};

    -- Grant table permissions
    GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO ${APP_USER};
    GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO ${APP_USER};

    -- Set default privileges for future objects
    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO ${APP_USER};
    ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO ${APP_USER};
    "

    log_step "Running SQL to create user and grant permissions..."

    # Run SQL commands
    echo "$SQL_CREATE_USER" | psql "$DATABASE_URL" --quiet

    if [ $? -eq 0 ]; then
        log_info "User created successfully!"
        echo ""
        echo "New database connection string:"
        echo "postgresql://${APP_USER}:${APP_PASSWORD}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=require"
        echo ""
        echo "Update 1Password with:"
        echo "  op item edit $OP_ITEM --vault $OP_VAULT \\"
        echo "    \"DATABASE_URL=postgresql://${APP_USER}:${APP_PASSWORD}@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=require\""
    else
        log_error "Failed to create user"
        exit 1
    fi

    exit 0
fi

# Grant permissions to existing user
log_step "Granting permissions to user: $DB_USER"

SQL_GRANT_PERMISSIONS="
-- Grant schema permissions
GRANT USAGE ON SCHEMA public TO ${DB_USER};
GRANT CREATE ON SCHEMA public TO ${DB_USER};

-- Grant all privileges on existing objects
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO ${DB_USER};
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO ${DB_USER};

-- Set default privileges for future objects (created by doadmin migrations)
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO ${DB_USER};
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO ${DB_USER};
"

# For this to work, we need to connect as doadmin
# The DATABASE_URL might be for the app user, so we need the doadmin URL

# Check if we have a separate DOADMIN_DATABASE_URL
DOADMIN_URL=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DOADMIN_DATABASE_URL 2>/dev/null || true)

if [ -z "$DOADMIN_URL" ]; then
    log_warn "No DOADMIN_DATABASE_URL found in 1Password"
    echo ""
    echo "To grant permissions, you need to connect as doadmin."
    echo ""
    echo "Option 1: Add doadmin URL to 1Password"
    echo "  op item edit $OP_ITEM --vault $OP_VAULT \\"
    echo "    \"DOADMIN_DATABASE_URL=postgresql://doadmin:PASSWORD@${DB_HOST}:${DB_PORT}/${DB_NAME}?sslmode=require\""
    echo ""
    echo "Option 2: Run SQL manually via DigitalOcean console"
    echo "  Go to: https://cloud.digitalocean.com/databases"
    echo "  Select your database cluster"
    echo "  Click 'Launch Console' or 'SQL Mode'"
    echo "  Run the following SQL:"
    echo ""
    echo "$SQL_GRANT_PERMISSIONS"
    echo ""
    echo "Option 3: Use the psql command directly"
    echo "  PGPASSWORD=<doadmin_password> psql -h ${DB_HOST} -p ${DB_PORT} -U doadmin -d ${DB_NAME}"
    echo ""
    exit 1
fi

log_step "Running SQL to grant permissions..."

echo "$SQL_GRANT_PERMISSIONS" | psql "$DOADMIN_URL" --quiet

if [ $? -eq 0 ]; then
    log_info "Permissions granted successfully!"
    echo ""
    echo "User '$DB_USER' now has full permissions on schema 'public'"
    echo ""
    echo "Verify with:"
    echo "  psql \"$DATABASE_URL\" -c \"\\dp\""
else
    log_error "Failed to grant permissions"
    echo ""
    echo "You may need to run the SQL manually via DigitalOcean console."
    exit 1
fi

# Test connection with app user
log_step "Testing connection with application user..."

if psql "$DATABASE_URL" -c "SELECT 1;" --quiet 2>/dev/null; then
    log_info "Connection test successful!"
else
    log_warn "Connection test failed. Check the DATABASE_URL and try again."
fi

echo ""
log_info "Database setup complete!"
echo ""
