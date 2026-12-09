#!/bin/bash
set -e

# DigitalOcean Container Logs Script
# Usage: ./scripts/do-logs.sh <environment> [follow]
# Example: ./scripts/do-logs.sh staging
# Example: ./scripts/do-logs.sh staging follow

ENVIRONMENT=${1:-staging}
FOLLOW=${2:-}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Load configuration
if [ -f "$PROJECT_ROOT/.env.do" ]; then
    source "$PROJECT_ROOT/.env.do"
fi

CONTAINER_NAME="authkit-${ENVIRONMENT}"

echo "📋 Fetching logs for $ENVIRONMENT..."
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

# Fetch logs
if [ "$FOLLOW" == "follow" ] || [ "$FOLLOW" == "-f" ]; then
    echo "📡 Following logs (Ctrl+C to exit)..."
    echo ""
    ssh -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no root@"$DROPLET_IP" \
        "docker logs -f $CONTAINER_NAME"
else
    echo "📄 Last 100 log lines:"
    echo ""
    ssh -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no root@"$DROPLET_IP" \
        "docker logs --tail 100 $CONTAINER_NAME"
fi

# Clean up
rm -f "$SSH_KEY_PATH"
