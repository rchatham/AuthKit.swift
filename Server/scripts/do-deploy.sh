#!/bin/bash
set -e

# DigitalOcean Application Deployment Script
# Usage: ./scripts/do-deploy.sh <environment>
# Example: ./scripts/do-deploy.sh staging

ENVIRONMENT=${1:-staging}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Load configuration from .env.do if it exists
if [ -f "$PROJECT_ROOT/.env.do" ]; then
    echo "📋 Loading configuration from .env.do..."
    source "$PROJECT_ROOT/.env.do"
fi

# Configuration
OP_VAULT=${OP_VAULT:-AuthKit}
OP_ITEM="authkit-${ENVIRONMENT}"
DOCKER_IMAGE="authkit-server:${ENVIRONMENT}"
CONTAINER_NAME="authkit-${ENVIRONMENT}"

echo "📦 AuthKit DigitalOcean Deployment"
echo "==================================="
echo "Environment: $ENVIRONMENT"
echo ""

# Check prerequisites
echo "🔍 Checking prerequisites..."
if ! command -v doctl &> /dev/null; then
    echo "❌ doctl CLI not found. Install with: brew install doctl"
    exit 1
fi

if ! command -v docker &> /dev/null; then
    echo "❌ Docker not found. Install from: https://docker.com"
    exit 1
fi

# Verify doctl authentication
if ! doctl account get &> /dev/null; then
    echo "❌ doctl not authenticated. Run: doctl auth init"
    exit 1
fi

echo "✅ Prerequisites verified"
echo ""

# Load secrets from cached file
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
if [ -z "$DROPLET_ID" ] || [ -z "$DROPLET_IP" ] || [ -z "$DATABASE_URL" ]; then
    echo "❌ Missing required secrets in $SECRETS_FILE"
    echo "   Run 'make do-sync-secrets ENV=$ENVIRONMENT' to refresh secrets"
    exit 1
fi

if [ -z "$REDIS_URL" ]; then
    echo "⚠️  REDIS_URL not configured - server will use database-based rate limiting"
fi

echo "✅ Secrets loaded from cache"
echo ""

# Build Docker image from repo root (needed for local package dependency)
echo "🏗️  Building Docker image..."
cd "$PROJECT_ROOT/.."
docker build --platform linux/amd64 -t "$DOCKER_IMAGE" -f Dockerfile.server .
cd "$PROJECT_ROOT"
echo "✅ Docker image built: $DOCKER_IMAGE"
echo ""

# Save Docker image to tarball for transfer
echo "📦 Saving Docker image to tarball..."
IMAGE_TARBALL="/tmp/authkit-${ENVIRONMENT}.tar"
docker save "$DOCKER_IMAGE" -o "$IMAGE_TARBALL"
echo "✅ Image saved to $IMAGE_TARBALL"
echo ""

# Write SSH key from cached secrets to temp file
echo "🔐 Setting up SSH key from cached secrets..."
SSH_KEY_PATH="/tmp/authkit-${ENVIRONMENT}-key"
echo "$SSH_PRIVATE_KEY" > "$SSH_KEY_PATH"
chmod 600 "$SSH_KEY_PATH"
echo "✅ SSH key ready"
echo ""

# Test SSH connection
echo "🔌 Testing SSH connection to $DROPLET_IP..."
if ! ssh -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no -o ConnectTimeout=10 root@"$DROPLET_IP" "echo '✅ SSH connection successful'" 2>/dev/null; then
    echo "❌ SSH connection failed. Check if droplet is running and SSH key is correct"
    rm -f "$SSH_KEY_PATH"
    exit 1
fi
echo ""

# Transfer Docker image to droplet
echo "🚀 Transferring Docker image to droplet (this may take a few minutes)..."
scp -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no "$IMAGE_TARBALL" root@"$DROPLET_IP":/tmp/
echo "✅ Image transferred"
echo ""

# Deploy on droplet
echo "🎯 Deploying application on droplet..."
ssh -i "$SSH_KEY_PATH" -o StrictHostKeyChecking=no root@"$DROPLET_IP" bash <<EOF
set -e

echo "📦 Loading Docker image..."
docker load -i /tmp/authkit-${ENVIRONMENT}.tar
rm /tmp/authkit-${ENVIRONMENT}.tar

echo "🛑 Stopping existing container (if any)..."
docker stop $CONTAINER_NAME 2>/dev/null || true
docker rm $CONTAINER_NAME 2>/dev/null || true

echo "🚀 Starting new container..."
docker run -d \
  --name $CONTAINER_NAME \
  --restart unless-stopped \
  -p 8080:8080 \
  -e VAPOR_ENV=production \
  -e SERVER_HOST=0.0.0.0 \
  -e SERVER_PORT=8080 \
  -e DATABASE_URL='$DATABASE_URL' \
  -e JWT_SECRET='$JWT_SECRET' \
  -e CORS_ALLOWED_ORIGINS='$CORS_ALLOWED_ORIGINS' \
  -e BASE_URL='$BASE_URL' \
  ${REDIS_URL:+-e REDIS_URL='$REDIS_URL'} \
  ${SMTP_HOST:+-e SMTP_HOST='$SMTP_HOST'} \
  ${SMTP_PORT:+-e SMTP_PORT='$SMTP_PORT'} \
  ${SMTP_USERNAME:+-e SMTP_USERNAME='$SMTP_USERNAME'} \
  ${SMTP_PASSWORD:+-e SMTP_PASSWORD='$SMTP_PASSWORD'} \
  ${SMTP_FROM_EMAIL:+-e SMTP_FROM_EMAIL='$SMTP_FROM_EMAIL'} \
  ${SMTP_FROM_NAME:+-e SMTP_FROM_NAME='$SMTP_FROM_NAME'} \
  $DOCKER_IMAGE

echo "⏳ Waiting for container to start..."
sleep 5

echo "📊 Container status:"
docker ps --filter name=$CONTAINER_NAME

echo "📋 Container logs:"
docker logs $CONTAINER_NAME --tail 20
EOF

echo "✅ Application deployed"
echo ""

# Clean up local files
rm -f "$SSH_KEY_PATH" "$IMAGE_TARBALL"

# Health check
echo "🏥 Running health check..."
sleep 3

if curl -sf "http://${DROPLET_IP}:8080/health" > /dev/null 2>&1; then
    echo "✅ Health check passed!"
    echo ""
    echo "🎉 Deployment Complete!"
    echo "======================"
    echo ""
    echo "📍 Server URL: http://${DROPLET_IP}:8080"
    echo "🏥 Health Check: http://${DROPLET_IP}:8080/health"
    echo ""
    echo "📋 Available Endpoints:"
    echo "   POST   /auth/register        - User registration"
    echo "   POST   /auth/login           - User login"
    echo "   POST   /auth/refresh         - Refresh token"
    echo "   GET    /profile              - User profile (authenticated)"
    echo "   POST   /logout               - Logout (authenticated)"
    echo "   GET    /health               - Health check"
    echo ""
    echo "📝 Next Steps:"
    echo "   1. Test the endpoints: make do-test ENV=$ENVIRONMENT"
    echo "   2. View logs: make do-logs ENV=$ENVIRONMENT"
    echo "   3. SSH to server: make do-ssh ENV=$ENVIRONMENT"
    echo "   4. Configure DNS to point to $DROPLET_IP"
    echo "   5. Set up SSL with: certbot --nginx -d yourdomain.com"
    echo ""
else
    echo "⚠️  Health check failed. Server may still be starting..."
    echo "   Check logs with: make do-logs ENV=$ENVIRONMENT"
    echo "   Or SSH to server: ssh -i <key-from-1password> root@$DROPLET_IP"
    exit 1
fi
