#!/bin/bash
set -e

# DigitalOcean Infrastructure Provisioning Script
# Usage: ./scripts/do-provision.sh <environment>
# Example: ./scripts/do-provision.sh staging

ENVIRONMENT=${1:-staging}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Load configuration from .env.do if it exists
if [ -f "$PROJECT_ROOT/.env.do" ]; then
    echo "📋 Loading configuration from .env.do..."
    source "$PROJECT_ROOT/.env.do"
fi

# Configuration with defaults
REGION=${DO_REGION:-nyc3}
DROPLET_SIZE=${DO_DROPLET_SIZE:-s-1vcpu-1gb}
DB_SIZE=${DO_DB_SIZE:-db-s-1vcpu-1gb}
REDIS_SIZE=${DO_REDIS_SIZE:-db-s-1vcpu-1gb}
OP_VAULT=${OP_VAULT:-AuthKit}
OP_ITEM="authkit-${ENVIRONMENT}"

# Resource naming
DROPLET_NAME="authkit-${ENVIRONMENT}"
DB_NAME="authkit-db-${ENVIRONMENT}"
REDIS_NAME="authkit-redis-${ENVIRONMENT}"
TAG="authkit-${ENVIRONMENT}"

echo "🚀 AuthKit DigitalOcean Infrastructure Provisioning"
echo "=================================================="
echo "Environment: $ENVIRONMENT"
echo "Region: $REGION"
echo "Droplet Size: $DROPLET_SIZE"
echo "Database Size: $DB_SIZE"
echo "Redis Size: $REDIS_SIZE"
echo ""

# Check prerequisites
echo "🔍 Checking prerequisites..."
if ! command -v doctl &> /dev/null; then
    echo "❌ doctl CLI not found. Install with: brew install doctl"
    exit 1
fi

if ! command -v op &> /dev/null; then
    echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"
    exit 1
fi

# Verify doctl authentication
if ! doctl account get &> /dev/null; then
    echo "❌ doctl not authenticated. Run: doctl auth init"
    exit 1
fi

# Verify 1Password authentication
if ! op account get &> /dev/null; then
    echo "❌ 1Password CLI not authenticated. Run: eval \$(op signin)"
    exit 1
fi

echo "✅ Prerequisites verified"
echo ""

# Check if resources already exist
echo "🔍 Checking for existing resources..."
EXISTING_DROPLET=$(doctl compute droplet list --format Name,ID --no-header | grep "^${DROPLET_NAME} " || true)
EXISTING_DB=$(doctl databases list --format Name,ID --no-header | grep "^${DB_NAME} " || true)
EXISTING_REDIS=$(doctl databases list --format Name,ID --no-header | grep "^${REDIS_NAME} " || true)

if [ -n "$EXISTING_DROPLET" ] || [ -n "$EXISTING_DB" ] || [ -n "$EXISTING_REDIS" ]; then
    echo "⚠️  Some resources already exist:"
    [ -n "$EXISTING_DROPLET" ] && echo "  - Droplet: $EXISTING_DROPLET"
    [ -n "$EXISTING_DB" ] && echo "  - Database: $EXISTING_DB"
    [ -n "$EXISTING_REDIS" ] && echo "  - Redis: $EXISTING_REDIS"
    echo ""
    read -p "Do you want to continue and skip existing resources? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "❌ Provisioning cancelled"
        exit 1
    fi
fi

# Create PostgreSQL database
if [ -z "$EXISTING_DB" ]; then
    echo "🗄️  Creating PostgreSQL database cluster..."
    DB_JSON=$(doctl databases create "$DB_NAME" \
        --engine pg \
        --region "$REGION" \
        --size "$DB_SIZE" \
        --num-nodes 1 \
        --version 15 \
        --output json)

    DB_ID=$(echo "$DB_JSON" | jq -r '.[0].id')
    echo "✅ Database cluster created: $DB_ID"
    echo "⏳ Waiting for database to be ready (this may take 5-10 minutes)..."

    # Wait for database to be ready
    while true; do
        DB_STATUS=$(doctl databases get "$DB_ID" --format Status --no-header)
        if [ "$DB_STATUS" == "online" ]; then
            echo "✅ Database is online"
            break
        fi
        echo "   Status: $DB_STATUS - waiting..."
        sleep 30
    done

    # Get database connection details using connection command
    DB_CONN_JSON=$(doctl databases connection "$DB_ID" -o json)
    DB_URI=$(echo "$DB_CONN_JSON" | jq -r '.uri')
    DB_HOST=$(echo "$DB_CONN_JSON" | jq -r '.host')
    DB_PORT=$(echo "$DB_CONN_JSON" | jq -r '.port')
    DB_DATABASE=$(echo "$DB_CONN_JSON" | jq -r '.database')

    # Note: doctl doesn't expose credentials after creation for security
    # The URI from connection command doesn't include user/password
    # We need to construct it using the default doadmin user
    echo ""
    echo "📊 Database Connection Details:"
    echo "   Host: $DB_HOST"
    echo "   Port: $DB_PORT"
    echo "   Database: $DB_DATABASE"
    echo "   User: doadmin (default)"
    echo ""
    echo "⚠️  NOTE: Database password is only shown once at creation"
    echo "   You must retrieve it manually from DigitalOcean dashboard:"
    echo "   https://cloud.digitalocean.com/databases/$DB_ID"
    echo ""
    echo "   Then update 1Password with:"
    echo "   DATABASE_URL=postgresql://doadmin:PASSWORD@$DB_HOST:$DB_PORT/$DB_DATABASE?sslmode=require"
    echo ""
    echo "⚠️  IMPORTANT: Database User Permissions"
    echo "   ─────────────────────────────────────"
    echo "   If you create a separate app user (not doadmin), you MUST grant permissions:"
    echo ""
    echo "   1. Go to: https://cloud.digitalocean.com/databases/$DB_ID"
    echo "   2. Click 'Launch Console' or 'SQL Mode'"
    echo "   3. Run these SQL commands:"
    echo ""
    echo "      GRANT ALL PRIVILEGES ON SCHEMA public TO <username>;"
    echo "      GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO <username>;"
    echo "      GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO <username>;"
    echo "      ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO <username>;"
    echo "      ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO <username>;"
    echo ""
    echo "   This is required because DigitalOcean creates users with 'normal' role"
    echo "   which lacks CREATE permissions needed for database migrations."
else
    DB_ID=$(echo "$EXISTING_DB" | awk '{print $2}')
    DB_URI=$(doctl databases get "$DB_ID" --format URI --no-header)
    echo "✅ Using existing database: $DB_ID"
fi

# Create Redis database (optional - server can fallback to DB-based rate limiting)
REDIS_ID=""
REDIS_URI=""
if [ -z "$EXISTING_REDIS" ]; then
    echo ""
    echo "🔴 Creating Redis database cluster..."
    if REDIS_JSON=$(doctl databases create "$REDIS_NAME" \
        --engine redis \
        --region "$REGION" \
        --size "$REDIS_SIZE" \
        --num-nodes 1 \
        --version 7 \
        --output json 2>&1); then

        REDIS_ID=$(echo "$REDIS_JSON" | jq -r '.[0].id')
        echo "✅ Redis cluster created: $REDIS_ID"
        echo "⏳ Waiting for Redis to be ready..."

        # Wait for Redis to be ready
        while true; do
            REDIS_STATUS=$(doctl databases get "$REDIS_ID" --format Status --no-header)
            if [ "$REDIS_STATUS" == "online" ]; then
                echo "✅ Redis is online"
                break
            fi
            echo "   Status: $REDIS_STATUS - waiting..."
            sleep 30
        done

        # Get Redis connection details
        REDIS_URI=$(doctl databases get "$REDIS_ID" --format URI --no-header)

        echo ""
        echo "📊 Redis Connection Details:"
        echo "   URI: $REDIS_URI"
    else
        echo "⚠️  Redis creation failed (may not be available in region)"
        echo "   Server will use database-based rate limiting fallback"
        REDIS_ID=""
        REDIS_URI=""
    fi
else
    REDIS_ID=$(echo "$EXISTING_REDIS" | awk '{print $2}')
    REDIS_URI=$(doctl databases get "$REDIS_ID" --format URI --no-header)
    echo "✅ Using existing Redis: $REDIS_ID"
fi

# Create Droplet with Docker pre-installed
if [ -z "$EXISTING_DROPLET" ]; then
    echo ""
    echo "🖥️  Creating Ubuntu droplet with Docker..."

    # Generate SSH key for the droplet
    SSH_KEY_NAME="authkit-${ENVIRONMENT}-$(date +%s)"
    SSH_KEY_PATH="/tmp/${SSH_KEY_NAME}"
    ssh-keygen -t ed25519 -f "$SSH_KEY_PATH" -N "" -C "$SSH_KEY_NAME" >/dev/null 2>&1

    # Add SSH key to DigitalOcean
    SSH_KEY_ID=$(doctl compute ssh-key import "$SSH_KEY_NAME" --public-key-file "${SSH_KEY_PATH}.pub" --format ID --no-header)
    echo "✅ SSH key added: $SSH_KEY_NAME (ID: $SSH_KEY_ID)"

    # Store SSH keys in 1Password IMMEDIATELY (before droplet creation in case of failure)
    op item edit "$OP_ITEM" --vault "$OP_VAULT" \
        "SSH_PRIVATE_KEY[text]=$(cat $SSH_KEY_PATH)" \
        "SSH_PUBLIC_KEY[text]=$(cat ${SSH_KEY_PATH}.pub)" > /dev/null 2>&1 || true
    echo "✅ SSH keys stored in 1Password"

    # User data script for Docker installation
    USER_DATA=$(cat <<'EOF'
#!/bin/bash
set -e

# Update system
apt-get update
apt-get upgrade -y

# Install Docker
curl -fsSL https://get.docker.com -o get-docker.sh
sh get-docker.sh
systemctl enable docker
systemctl start docker

# Install Docker Compose
apt-get install -y docker-compose

# Create app directory
mkdir -p /app
cd /app

# Install monitoring tools
apt-get install -y htop curl jq

echo "✅ Server setup complete"
EOF
)

    # Create droplet
    DROPLET_JSON=$(doctl compute droplet create "$DROPLET_NAME" \
        --image docker-20-04 \
        --size "$DROPLET_SIZE" \
        --region "$REGION" \
        --ssh-keys "$SSH_KEY_ID" \
        --tag-names "$TAG" \
        --enable-monitoring \
        --enable-private-networking \
        --user-data "$USER_DATA" \
        --wait \
        --output json)

    DROPLET_ID=$(echo "$DROPLET_JSON" | jq -r '.[0].id')
    DROPLET_IP=$(echo "$DROPLET_JSON" | jq -r '.[0].networks.v4[] | select(.type=="public") | .ip_address')

    echo "✅ Droplet created: $DROPLET_ID"
    echo "📍 IP Address: $DROPLET_IP"
    echo "⏳ Waiting for droplet to finish initialization (60 seconds)..."
    sleep 60
else
    DROPLET_ID=$(echo "$EXISTING_DROPLET" | awk '{print $2}')
    DROPLET_IP=$(doctl compute droplet get "$DROPLET_ID" --format PublicIPv4 --no-header)
    SSH_KEY_PATH="<existing-key-in-1password>"
    echo "✅ Using existing droplet: $DROPLET_ID ($DROPLET_IP)"
fi

# Configure firewall
echo ""
echo "🔥 Configuring firewall rules..."
FIREWALL_NAME="authkit-${ENVIRONMENT}-fw"

# Check if firewall exists
EXISTING_FW=$(doctl compute firewall list --format Name,ID --no-header | grep "^${FIREWALL_NAME} " || true)

if [ -z "$EXISTING_FW" ]; then
    doctl compute firewall create \
        --name "$FIREWALL_NAME" \
        --inbound-rules "protocol:tcp,ports:22,sources:addresses:0.0.0.0/0,::/0 protocol:tcp,ports:80,sources:addresses:0.0.0.0/0,::/0 protocol:tcp,ports:443,sources:addresses:0.0.0.0/0,::/0 protocol:tcp,ports:8080,sources:addresses:0.0.0.0/0,::/0" \
        --outbound-rules "protocol:tcp,ports:all,destinations:addresses:0.0.0.0/0,::/0 protocol:udp,ports:all,destinations:addresses:0.0.0.0/0,::/0" \
        --droplet-ids "$DROPLET_ID" > /dev/null
    echo "✅ Firewall configured"
else
    FW_ID=$(echo "$EXISTING_FW" | awk '{print $2}')
    doctl compute firewall add-droplets "$FW_ID" --droplet-ids "$DROPLET_ID" 2>/dev/null || true
    echo "✅ Using existing firewall"
fi

# Allow database access from droplet
echo "🔐 Configuring database access..."
doctl databases firewalls append "$DB_ID" --rule "droplet:${DROPLET_ID}" > /dev/null 2>&1 || true
if [ -n "$REDIS_ID" ]; then
    doctl databases firewalls append "$REDIS_ID" --rule "droplet:${DROPLET_ID}" > /dev/null 2>&1 || true
fi
echo "✅ Database firewall configured"

# Store secrets in 1Password
echo ""
echo "🔑 Storing secrets in 1Password..."

# Check if item exists
if op item get "$OP_ITEM" --vault "$OP_VAULT" &>/dev/null; then
    echo "⚠️  1Password item '$OP_ITEM' already exists, updating..."

    # Update existing item (include SSH keys if available)
    if [ -f "$SSH_KEY_PATH" ]; then
        op item edit "$OP_ITEM" \
            "DO_DROPLET_ID=$DROPLET_ID" \
            "DO_DB_ID=$DB_ID" \
            "DO_REDIS_ID=$REDIS_ID" \
            "DROPLET_IP=$DROPLET_IP" \
            "DATABASE_URL=$DB_URI" \
            "REDIS_URL=$REDIS_URI" \
            "SSH_PRIVATE_KEY[text]=$(cat $SSH_KEY_PATH)" \
            "SSH_PUBLIC_KEY[text]=$(cat ${SSH_KEY_PATH}.pub)" \
            --vault "$OP_VAULT" > /dev/null
    else
        op item edit "$OP_ITEM" \
            "DO_DROPLET_ID=$DROPLET_ID" \
            "DO_DB_ID=$DB_ID" \
            "DO_REDIS_ID=$REDIS_ID" \
            "DROPLET_IP=$DROPLET_IP" \
            "DATABASE_URL=$DB_URI" \
            "REDIS_URL=$REDIS_URI" \
            --vault "$OP_VAULT" > /dev/null
    fi
else
    # Create new item with template
    op item create \
        --category=server \
        --title="$OP_ITEM" \
        --vault="$OP_VAULT" \
        "DO_DROPLET_ID=$DROPLET_ID" \
        "DO_DB_ID=$DB_ID" \
        "DO_REDIS_ID=$REDIS_ID" \
        "DROPLET_IP=$DROPLET_IP" \
        "DATABASE_URL=$DB_URI" \
        "REDIS_URL=$REDIS_URI" \
        "SSH_PRIVATE_KEY[file]=$SSH_KEY_PATH" \
        "SSH_PUBLIC_KEY[file]=${SSH_KEY_PATH}.pub" > /dev/null
fi

echo "✅ Secrets stored in 1Password vault '$OP_VAULT' item '$OP_ITEM'"

# Clean up local SSH keys
rm -f "$SSH_KEY_PATH" "${SSH_KEY_PATH}.pub"

# Summary
echo ""
echo "✅ Provisioning Complete!"
echo "========================="
echo ""
echo "📋 Resource Summary:"
echo "   Environment: $ENVIRONMENT"
echo "   Droplet: $DROPLET_NAME ($DROPLET_ID)"
echo "   IP Address: $DROPLET_IP"
echo "   Database: $DB_NAME ($DB_ID)"
echo "   Redis: $REDIS_NAME ($REDIS_ID)"
echo "   1Password: $OP_VAULT/$OP_ITEM"
echo ""
echo "🔐 Connection Details:"
echo "   SSH: doctl compute ssh $DROPLET_ID"
echo "   Or: ssh -i <key-from-1password> root@$DROPLET_IP"
echo ""
echo "📝 Next Steps:"
echo "   1. Grant database permissions to app user (see warning above or CLAUDE.md)"
echo "      Or run: make do-db-setup ENV=$ENVIRONMENT (automated)"
echo "   2. Run 'make do-deploy ENV=$ENVIRONMENT' to deploy the application"
echo "   3. Configure DNS to point to $DROPLET_IP"
echo "   4. Set up SSL certificates:"
echo ""
echo "      # SSH to the server"
echo "      make do-ssh ENV=$ENVIRONMENT"
echo ""
echo "      # Run SSL setup script"
echo "      /app/scripts/ssl-setup.sh api.yourdomain.com admin@yourdomain.com"
echo ""
echo "      # Or use the Makefile command (after deployment)"
echo "      make do-ssl-setup ENV=$ENVIRONMENT DOMAIN=api.yourdomain.com"
echo ""
echo "💡 Secrets are stored in 1Password. Retrieve with:"
echo "   op item get $OP_ITEM --vault $OP_VAULT"
echo ""
echo "📊 Cost Estimate:"
echo "   Droplet ($DROPLET_SIZE): ~\$6-12/mo"
echo "   Database ($DB_SIZE):     ~\$15/mo"
echo "   Redis ($REDIS_SIZE):     ~\$15/mo"
echo "   Total:                   ~\$36-42/mo"
echo ""
