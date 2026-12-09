#!/bin/bash
set -e

# DigitalOcean Infrastructure Teardown Script
# Usage: ./scripts/do-teardown.sh <environment>
# Example: ./scripts/do-teardown.sh staging

ENVIRONMENT=${1:-staging}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Load configuration
if [ -f "$PROJECT_ROOT/.env.do" ]; then
    source "$PROJECT_ROOT/.env.do"
fi

OP_VAULT=${OP_VAULT:-AuthKit}
OP_ITEM="authkit-${ENVIRONMENT}"

echo "🗑️  AuthKit DigitalOcean Infrastructure Teardown"
echo "=============================================="
echo "Environment: $ENVIRONMENT"
echo ""

# Warning
echo "⚠️  WARNING: This will permanently delete all resources!"
echo "   - Droplet and all data on it"
echo "   - PostgreSQL database cluster (all data will be lost)"
echo "   - Redis database cluster"
echo "   - Firewall rules"
echo "   - SSH keys"
echo ""
read -p "Are you sure you want to continue? Type 'yes' to confirm: " -r
if [[ $REPLY != "yes" ]]; then
    echo "❌ Teardown cancelled"
    exit 0
fi
echo ""

# Check prerequisites
if ! command -v doctl &> /dev/null; then
    echo "❌ doctl CLI not found. Install with: brew install doctl"
    exit 1
fi

if ! command -v op &> /dev/null; then
    echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"
    exit 1
fi

if ! doctl account get &> /dev/null; then
    echo "❌ doctl not authenticated. Run: doctl auth init"
    exit 1
fi

if ! op account get &> /dev/null; then
    echo "❌ 1Password CLI not authenticated. Run: eval \$(op signin)"
    exit 1
fi

# Fetch resource IDs from 1Password
echo "🔑 Fetching resource IDs from 1Password..."
if ! op item get "$OP_ITEM" --vault "$OP_VAULT" &>/dev/null; then
    echo "⚠️  1Password item '$OP_ITEM' not found in vault '$OP_VAULT'"
    echo "   Will attempt to find resources by name..."
    DROPLET_ID=""
    DB_ID=""
    REDIS_ID=""
else
    DROPLET_ID=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DO_DROPLET_ID 2>/dev/null || echo "")
    DB_ID=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DO_DB_ID 2>/dev/null || echo "")
    REDIS_ID=$(op item get "$OP_ITEM" --vault "$OP_VAULT" --fields DO_REDIS_ID 2>/dev/null || echo "")
fi

# Resource naming (for fallback lookup)
DROPLET_NAME="authkit-${ENVIRONMENT}"
DB_NAME="authkit-db-${ENVIRONMENT}"
REDIS_NAME="authkit-redis-${ENVIRONMENT}"
FIREWALL_NAME="authkit-${ENVIRONMENT}-fw"
TAG="authkit-${ENVIRONMENT}"

# Find resources if IDs not in 1Password
if [ -z "$DROPLET_ID" ]; then
    echo "🔍 Looking up droplet by name: $DROPLET_NAME..."
    DROPLET_ID=$(doctl compute droplet list --format Name,ID --no-header | grep "^${DROPLET_NAME} " | awk '{print $2}' || echo "")
fi

if [ -z "$DB_ID" ]; then
    echo "🔍 Looking up database by name: $DB_NAME..."
    DB_ID=$(doctl databases list --format Name,ID --no-header | grep "^${DB_NAME} " | awk '{print $2}' || echo "")
fi

if [ -z "$REDIS_ID" ]; then
    echo "🔍 Looking up Redis by name: $REDIS_NAME..."
    REDIS_ID=$(doctl databases list --format Name,ID --no-header | grep "^${REDIS_NAME} " | awk '{print $2}' || echo "")
fi

# Summary of what will be deleted
echo ""
echo "📋 Resources to be deleted:"
if [ -n "$DROPLET_ID" ]; then
    echo "   ✓ Droplet: $DROPLET_NAME ($DROPLET_ID)"
else
    echo "   ✗ Droplet: Not found"
fi

if [ -n "$DB_ID" ]; then
    echo "   ✓ Database: $DB_NAME ($DB_ID)"
else
    echo "   ✗ Database: Not found"
fi

if [ -n "$REDIS_ID" ]; then
    echo "   ✓ Redis: $REDIS_NAME ($REDIS_ID)"
else
    echo "   ✗ Redis: Not found"
fi

if [ -z "$DROPLET_ID" ] && [ -z "$DB_ID" ] && [ -z "$REDIS_ID" ]; then
    echo ""
    echo "⚠️  No resources found to delete"
    exit 0
fi

echo ""
read -p "Proceed with deletion? Type 'DELETE' to confirm: " -r
if [[ $REPLY != "DELETE" ]]; then
    echo "❌ Teardown cancelled"
    exit 0
fi

echo ""
echo "🗑️  Starting teardown..."
echo ""

# Delete droplet
if [ -n "$DROPLET_ID" ]; then
    echo "🖥️  Deleting droplet..."
    if doctl compute droplet delete "$DROPLET_ID" --force 2>/dev/null; then
        echo "✅ Droplet deleted: $DROPLET_ID"
    else
        echo "⚠️  Failed to delete droplet $DROPLET_ID (may already be deleted)"
    fi
else
    echo "⏭️  Skipping droplet deletion (not found)"
fi

# Delete firewall
echo "🔥 Deleting firewall..."
FW_ID=$(doctl compute firewall list --format Name,ID --no-header | grep "^${FIREWALL_NAME} " | awk '{print $2}' || echo "")
if [ -n "$FW_ID" ]; then
    if doctl compute firewall delete "$FW_ID" --force 2>/dev/null; then
        echo "✅ Firewall deleted: $FW_ID"
    else
        echo "⚠️  Failed to delete firewall $FW_ID"
    fi
else
    echo "⏭️  No firewall found to delete"
fi

# Delete SSH keys
echo "🔐 Deleting SSH keys..."
SSH_KEYS=$(doctl compute ssh-key list --format Name,ID --no-header | grep "authkit-${ENVIRONMENT}-" || echo "")
if [ -n "$SSH_KEYS" ]; then
    while read -r key_name key_id; do
        if doctl compute ssh-key delete "$key_id" --force 2>/dev/null; then
            echo "✅ SSH key deleted: $key_name ($key_id)"
        else
            echo "⚠️  Failed to delete SSH key $key_id"
        fi
    done <<< "$SSH_KEYS"
else
    echo "⏭️  No SSH keys found to delete"
fi

# Delete PostgreSQL database (with extra confirmation for production)
if [ -n "$DB_ID" ]; then
    if [ "$ENVIRONMENT" == "production" ]; then
        echo ""
        echo "⚠️  ⚠️  ⚠️  WARNING: PRODUCTION DATABASE ⚠️  ⚠️  ⚠️"
        echo "You are about to delete the PRODUCTION database!"
        echo "ALL DATA WILL BE PERMANENTLY LOST!"
        echo ""
        read -p "Type 'DELETE PRODUCTION DATABASE' to confirm: " -r
        if [[ $REPLY != "DELETE PRODUCTION DATABASE" ]]; then
            echo "❌ Database deletion cancelled"
            DB_ID=""
        fi
    fi

    if [ -n "$DB_ID" ]; then
        echo "🗄️  Deleting PostgreSQL database cluster (this may take a minute)..."
        if doctl databases delete "$DB_ID" --force 2>/dev/null; then
            echo "✅ Database deleted: $DB_ID"
        else
            echo "⚠️  Failed to delete database $DB_ID (may already be deleted)"
        fi
    fi
else
    echo "⏭️  Skipping database deletion (not found)"
fi

# Delete Redis database
if [ -n "$REDIS_ID" ]; then
    echo "🔴 Deleting Redis database cluster..."
    if doctl databases delete "$REDIS_ID" --force 2>/dev/null; then
        echo "✅ Redis deleted: $REDIS_ID"
    else
        echo "⚠️  Failed to delete Redis $REDIS_ID (may already be deleted)"
    fi
else
    echo "⏭️  Skipping Redis deletion (not found)"
fi

# Delete 1Password item
echo ""
echo "🔑 Deleting 1Password item..."
if op item get "$OP_ITEM" --vault "$OP_VAULT" &>/dev/null; then
    read -p "Delete 1Password item '$OP_ITEM'? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        if op item delete "$OP_ITEM" --vault "$OP_VAULT" 2>/dev/null; then
            echo "✅ 1Password item deleted"
        else
            echo "⚠️  Failed to delete 1Password item"
        fi
    else
        echo "⏭️  Keeping 1Password item (you can delete manually later)"
    fi
else
    echo "⏭️  No 1Password item found"
fi

# Summary
echo ""
echo "✅ Teardown Complete!"
echo "===================="
echo ""
echo "📋 Summary:"
echo "   Environment: $ENVIRONMENT"
echo "   All DigitalOcean resources have been deleted"
echo ""
echo "💡 Note: If you want to redeploy this environment:"
echo "   1. Run: make do-provision ENV=$ENVIRONMENT"
echo "   2. Run: make do-deploy ENV=$ENVIRONMENT"
echo ""
