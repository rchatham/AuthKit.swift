#!/bin/bash
# Simple deployment script that builds on the droplet
# Usage: ./simple-deploy.sh <droplet-ip>

set -e

DROPLET_IP=$1

if [ -z "$DROPLET_IP" ]; then
    echo "Usage: $0 <droplet-ip>"
    echo "Example: $0 138.197.114.217"
    exit 1
fi

echo "🚀 Simple AuthKit Deployment to $DROPLET_IP"
echo "==========================================="
echo ""

# Get secrets from 1Password
echo "🔑 Fetching secrets from 1Password..."
DATABASE_URL=$(op item get authkit-staging --vault AuthKit --fields DATABASE_URL)
JWT_SECRET=$(op item get authkit-staging --vault AuthKit --fields JWT_SECRET)

echo "✅ Secrets loaded"
echo ""

echo "📦 Installing Swift and dependencies on droplet..."
echo "   (This will take 5-10 minutes on first run)"
echo ""

# SSH and run setup script
ssh -o StrictHostKeyChecking=no root@$DROPLET_IP <<'ENDSSH'
# Install Swift if not already installed
if ! command -v swift &> /dev/null; then
    echo "Installing Swift..."
    apt-get update
    apt-get install -y wget binutils git gnupg2 libc6-dev libcurl4-openssl-dev \
        libedit2 libgcc-9-dev libpython3.8 libsqlite3-0 libstdc++-9-dev libxml2-dev \
        libz3-dev pkg-config tzdata zlib1g-dev

    cd /tmp
    wget https://download.swift.org/swift-5.9.2-release/ubuntu2004/swift-5.9.2-RELEASE/swift-5.9.2-RELEASE-ubuntu20.04.tar.gz
    tar xzf swift-5.9.2-RELEASE-ubuntu20.04.tar.gz
    mv swift-5.9.2-RELEASE-ubuntu20.04 /usr/share/swift
    ln -s /usr/share/swift/usr/bin/swift /usr/local/bin/swift
    ln -s /usr/share/swift/usr/bin/swiftc /usr/local/bin/swiftc
    rm swift-5.9.2-RELEASE-ubuntu20.04.tar.gz
fi

echo "✅ Swift installed: $(swift --version | head -1)"

# Create app directory
mkdir -p /app
cd /app

echo "✅ Ready for deployment"
ENDSSH

echo ""
echo "✅ Droplet prepared!"
echo ""
echo "📤 Transferring code to droplet..."

# Create a tarball of the Server directory
cd "$(dirname "$0")/../.."
tar czf /tmp/authkit-server.tar.gz \
    --exclude='.build' \
    --exclude='.swiftpm' \
    --exclude='*.xcodeproj' \
    Server/ Package.swift Sources/

# Transfer to droplet
scp -o StrictHostKeyChecking=no /tmp/authkit-server.tar.gz root@$DROPLET_IP:/app/
rm /tmp/authkit-server.tar.gz

echo "✅ Code transferred"
echo ""
echo "🔨 Building and starting server..."

# Build and run on droplet
ssh -o StrictHostKeyChecking=no root@$DROPLET_IP <<ENDSSH2
cd /app
tar xzf authkit-server.tar.gz
rm authkit-server.tar.gz

cd Server
swift build -c release

# Stop any existing server
pkill vapor-server || true

# Start server with environment variables
export DATABASE_URL="$DATABASE_URL"
export JWT_SECRET="$JWT_SECRET"
export VAPOR_ENV=production
export SERVER_HOST=0.0.0.0
export SERVER_PORT=8080

nohup .build/release/vapor-server serve > /var/log/authkit.log 2>&1 &

sleep 3

echo "✅ Server started!"
echo ""
echo "📋 Server logs:"
tail -20 /var/log/authkit.log
ENDSSH2

echo ""
echo "🏥 Testing health endpoint..."
sleep 2

if curl -sf http://$DROPLET_IP:8080/health > /dev/null; then
    echo "✅ Health check passed!"
    echo ""
    echo "🎉 Deployment Complete!"
    echo "======================"
    echo ""
    echo "📍 Server URL: http://$DROPLET_IP:8080"
    echo "🏥 Health: http://$DROPLET_IP:8080/health"
else
    echo "⚠️  Health check failed. Check logs:"
    echo "   ssh root@$DROPLET_IP 'tail -50 /var/log/authkit.log'"
fi
