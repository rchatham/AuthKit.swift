#!/bin/bash
set -e

# DigitalOcean SSH Connection Script
# Usage: ./scripts/do-ssh.sh <environment> [command]
# Example: ./scripts/do-ssh.sh staging
# Example: ./scripts/do-ssh.sh staging "docker ps"

ENVIRONMENT=${1:-staging}
REMOTE_CMD=${2:-}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Load configuration
if [ -f "$PROJECT_ROOT/.env.do" ]; then
    source "$PROJECT_ROOT/.env.do"
fi

CONTAINER_NAME="authkit-${ENVIRONMENT}"

echo "🔐 Connecting to $ENVIRONMENT droplet..."
echo ""

# Load secrets from cached file (consistent with do-deploy.sh)
SECRETS_FILE="$PROJECT_ROOT/.env.secrets.${ENVIRONMENT}"
echo "🔑 Loading secrets from $SECRETS_FILE..."

if [ ! -f "$SECRETS_FILE" ]; then
    echo "❌ Secrets file not found: $SECRETS_FILE"
    echo "   Run 'make do-sync-secrets ENV=$ENVIRONMENT' to sync secrets from 1Password"
    exit 1
fi

# Source the secrets file
source "$SECRETS_FILE"

# Verify required secrets
if [ -z "$DROPLET_IP" ]; then
    echo "❌ DROPLET_IP not found in $SECRETS_FILE"
    echo "   Run 'make do-sync-secrets ENV=$ENVIRONMENT' to refresh secrets"
    exit 1
fi

if [ -z "$SSH_PRIVATE_KEY" ]; then
    echo "❌ SSH_PRIVATE_KEY not found in $SECRETS_FILE"
    echo "   Run 'make do-sync-secrets ENV=$ENVIRONMENT' to refresh secrets"
    exit 1
fi

echo "✅ Secrets loaded from cache"
echo ""

# Write SSH key from cached secrets to temp file
SSH_KEY_PATH="/tmp/authkit-${ENVIRONMENT}-key"
echo "$SSH_PRIVATE_KEY" > "$SSH_KEY_PATH"
chmod 600 "$SSH_KEY_PATH"

echo "📍 IP Address: $DROPLET_IP"
echo "🔌 Connecting..."
echo ""

# Connect via SSH (with optional command)
if [ -n "$REMOTE_CMD" ]; then
    ssh -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no root@"$DROPLET_IP" "$REMOTE_CMD"
else
    ssh -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no root@"$DROPLET_IP"
fi

# Clean up on exit
rm -f "$SSH_KEY_PATH"
