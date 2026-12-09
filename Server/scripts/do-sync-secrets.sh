#!/bin/bash
#
# Sync secrets from 1Password to local .env.secrets file
# Usage: ./do-sync-secrets.sh <environment>
#
# This script fetches all deployment secrets from 1Password and caches them
# in a local .env.secrets file for faster deploys.
#

set -e

ENVIRONMENT="${1:-staging}"
OP_VAULT="AuthKit"
OP_ITEM="authkit-${ENVIRONMENT}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
SECRETS_FILE="${PROJECT_ROOT}/.env.secrets.${ENVIRONMENT}"

echo "🔄 Syncing secrets from 1Password..."
echo "   Environment: $ENVIRONMENT"
echo "   1Password item: $OP_ITEM"
echo "   Output file: $SECRETS_FILE"
echo ""

# Check prerequisites
if ! command -v op &> /dev/null; then
    echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"
    exit 1
fi

if ! op account get &> /dev/null; then
    echo "❌ 1Password CLI not authenticated. Run: eval \$(op signin)"
    exit 1
fi

# Check if item exists
if ! op item get "$OP_ITEM" --vault "$OP_VAULT" &>/dev/null; then
    echo "❌ 1Password item '$OP_ITEM' not found in vault '$OP_VAULT'"
    echo "   Run 'make do-provision ENV=$ENVIRONMENT' first to create infrastructure"
    exit 1
fi

echo "🔑 Fetching secrets from 1Password..."

# Fetch all secrets
DROPLET_ID=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DO_DROPLET_ID --reveal 2>/dev/null || echo "")
DROPLET_IP=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DROPLET_IP --reveal 2>/dev/null || echo "")
DATABASE_URL=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DATABASE_URL --reveal 2>/dev/null || echo "")
REDIS_URL=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields REDIS_URL --reveal 2>/dev/null || echo "")
JWT_SECRET=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields JWT_SECRET --reveal 2>/dev/null || echo "")

# Get optional SMTP credentials
SMTP_HOST=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SMTP_HOST --reveal 2>/dev/null || echo "")
SMTP_PORT=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SMTP_PORT --reveal 2>/dev/null || echo "587")
SMTP_USERNAME=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SMTP_USERNAME --reveal 2>/dev/null || echo "")
SMTP_PASSWORD=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SMTP_PASSWORD --reveal 2>/dev/null || echo "")
SMTP_FROM_EMAIL=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SMTP_FROM_EMAIL --reveal 2>/dev/null || echo "")
SMTP_FROM_NAME=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SMTP_FROM_NAME --reveal 2>/dev/null || echo "Auth Server")

# Get optional CORS configuration
CORS_ALLOWED_ORIGINS=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields CORS_ALLOWED_ORIGINS --reveal 2>/dev/null || echo "http://localhost:3000")
BASE_URL=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields BASE_URL --reveal 2>/dev/null || echo "http://${DROPLET_IP}:8080")

# Get SSH key (strip quotes that 1Password may add)
SSH_PRIVATE_KEY=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields SSH_PRIVATE_KEY --reveal 2>/dev/null | tr -d '"' || echo "")

# Validate required secrets
if [ -z "$DROPLET_ID" ] || [ -z "$DROPLET_IP" ] || [ -z "$DATABASE_URL" ]; then
    echo "❌ Missing required secrets in 1Password"
    echo "   Run 'make do-provision ENV=$ENVIRONMENT' to create infrastructure"
    exit 1
fi

# Generate JWT_SECRET if not set
if [ -z "$JWT_SECRET" ]; then
    echo "⚠️  JWT_SECRET not found. Generating new secret..."
    JWT_SECRET=$(openssl rand -base64 48)
    op item edit "$OP_ITEM" --vault "$OP_VAULT" "JWT_SECRET=$JWT_SECRET" > /dev/null
    echo "✅ JWT_SECRET generated and saved to 1Password"
fi

echo "📝 Writing secrets to $SECRETS_FILE..."

# Write to file (use heredoc to preserve multiline SSH key)
cat > "$SECRETS_FILE" << EOF
# AuthKit Deployment Secrets
# Environment: $ENVIRONMENT
# Synced from 1Password: $(date -Iseconds)
#
# DO NOT COMMIT THIS FILE TO VERSION CONTROL
#

# Infrastructure
DROPLET_ID="$DROPLET_ID"
DROPLET_IP="$DROPLET_IP"

# Database
DATABASE_URL="$DATABASE_URL"
REDIS_URL="$REDIS_URL"

# Authentication
JWT_SECRET="$JWT_SECRET"

# SMTP
SMTP_HOST="$SMTP_HOST"
SMTP_PORT="$SMTP_PORT"
SMTP_USERNAME="$SMTP_USERNAME"
SMTP_PASSWORD="$SMTP_PASSWORD"
SMTP_FROM_EMAIL="$SMTP_FROM_EMAIL"
SMTP_FROM_NAME="$SMTP_FROM_NAME"

# CORS
CORS_ALLOWED_ORIGINS="$CORS_ALLOWED_ORIGINS"
BASE_URL="$BASE_URL"

# SSH Key (multiline)
SSH_PRIVATE_KEY="$SSH_PRIVATE_KEY"
EOF

# Set secure permissions
chmod 600 "$SECRETS_FILE"

echo ""
echo "✅ Secrets synced successfully!"
echo ""
echo "📋 Summary:"
echo "   DROPLET_ID: $DROPLET_ID"
echo "   DROPLET_IP: $DROPLET_IP"
echo "   DATABASE_URL: ${DATABASE_URL:0:50}..."
echo "   REDIS_URL: ${REDIS_URL:-<not configured>}"
echo "   JWT_SECRET: ${JWT_SECRET:0:20}..."
echo "   SMTP_HOST: ${SMTP_HOST:-<not configured>}"
echo ""
echo "You can now run: make do-deploy ENV=$ENVIRONMENT"
