# Vapor AuthKit Example Makefile
# Usage: make [target]

.PHONY: help build server client demo clean kill-server install resolve test setup migrate db-reset docker-build docker-run
.PHONY: do-provision do-deploy do-teardown do-status do-logs do-ssh do-quick-deploy do-1password-template do-sync-secrets
.PHONY: do-ssl-setup do-db-setup

# Default target
help:
	@echo "Vapor AuthKit Example"
	@echo "====================="
	@echo ""
	@echo "Available targets:"
	@echo "  help        - Show this help message"
	@echo "  setup       - Initial setup (install deps + create .env)"
	@echo "  install     - Install dependencies"
	@echo "  build       - Build both server and client"
	@echo "  server      - Start the Vapor server"
	@echo "  client      - Run the client example"
	@echo "  demo        - Run full demo (server + client)"
	@echo "  test        - Test the server endpoints"
	@echo "  migrate     - Run database migrations"
	@echo "  db-reset    - Reset database and run migrations"
	@echo "  clean       - Clean build artifacts"
	@echo "  kill-server - Kill any running Vapor server"
	@echo "  docker-build - Build Docker image"
	@echo "  docker-run  - Run Docker container"
	@echo ""
	@echo "DigitalOcean Deployment:"
	@echo "  do-provision       - Create infrastructure (ENV=staging|production)"
	@echo "  do-deploy          - Deploy application (ENV=staging|production)"
	@echo "  do-teardown        - Destroy infrastructure (ENV=staging|production)"
	@echo "  do-status          - Check deployment status (ENV=staging|production)"
	@echo "  do-logs            - View container logs (ENV=staging|production)"
	@echo "  do-ssh             - SSH to droplet (ENV=staging|production)"
	@echo "  do-quick-deploy    - Provision + deploy (ENV=staging|production)"
	@echo "  do-sync-secrets    - Sync secrets from 1Password to local cache"
	@echo "  do-1password-template - Show 1Password secret structure"
	@echo "  do-ssl-setup       - Set up SSL/TLS (DOMAIN=api.example.com)"
	@echo "  do-db-setup        - Set up database user permissions"
	@echo ""
	@echo "Quick start:"
	@echo "  make setup  - Initial project setup"
	@echo "  make demo   - Run the complete example"
	@echo ""
	@echo "Deploy to DigitalOcean:"
	@echo "  make do-provision ENV=staging   - Create infrastructure"
	@echo "  make do-deploy ENV=staging      - Deploy application"

# Initial setup
setup:
	@echo "🚀 Setting up Vapor Auth Server..."
	@if [ ! -f .env ]; then \
		if [ -f .env.example ]; then \
			cp .env.example .env; \
			echo "✅ Created .env file from template"; \
		else \
			echo "⚠️  No .env.example file found"; \
		fi; \
	else \
		echo "✅ .env file already exists"; \
	fi
	@echo "📦 Resolving Swift package dependencies..."
	swift package resolve
	@echo "✅ Setup complete!"

# Install dependencies
install resolve:
	@echo "📦 Resolving Swift package dependencies..."
	swift package resolve

# Build targets
build: install
	@echo "🔨 Building server and client..."
	swift build

# Start the server in background
server: build
	@echo "🚀 Starting Vapor server..."
	@if pgrep -f "vapor-server" > /dev/null; then \
		echo "⚠️  Server already running. Use 'make kill-server' to stop it."; \
	else \
		swift run vapor-server & \
		echo "🔍 Waiting for server to start..."; \
		sleep 5; \
		if curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then \
			echo "✅ Server started successfully on http://127.0.0.1:8080"; \
		else \
			echo "❌ Server failed to start"; \
			exit 1; \
		fi; \
	fi

# Run the client
client: build
	@echo "📱 Running AuthKit client example..."
	@if ! curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then \
		echo "❌ Server not running. Start with 'make server' first."; \
		exit 1; \
	fi
	swift run vapor-client

# Run complete demo
demo: build
	@echo "🎬 Running complete Vapor AuthKit demo..."
	@echo "========================================"
	@make kill-server 2>/dev/null || true
	@echo ""
	@echo "1️⃣ Starting Vapor server..."
	@swift run vapor-server & \
	SERVER_PID=$$!; \
	echo "🔍 Waiting for server to start..."; \
	sleep 5; \
	if curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then \
		echo "✅ Server ready!"; \
		echo ""; \
		echo "2️⃣ Running client example..."; \
		echo ""; \
		swift run vapor-client; \
		echo ""; \
		echo "3️⃣ Stopping server..."; \
		kill $$SERVER_PID 2>/dev/null || true; \
		echo "✅ Demo completed!"; \
	else \
		echo "❌ Server failed to start"; \
		kill $$SERVER_PID 2>/dev/null || true; \
		exit 1; \
	fi

# Test server endpoints
test: build
	@echo "🧪 Testing server endpoints..."
	@if ! curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then \
		echo "❌ Server not running. Start with 'make server' first."; \
		exit 1; \
	fi
	@echo "Testing health endpoint..."
	@curl -s http://127.0.0.1:8080/health | jq '.' || echo "Health check failed"
	@echo ""
	@echo "Testing login endpoint..."
	@TOKEN=$$(curl -s -X POST http://127.0.0.1:8080/login \
		-H "Content-Type: application/json" \
		-d '{"email":"user@example.com","password":"test"}' | \
		jq -r '.token' 2>/dev/null); \
	if [ "$$TOKEN" != "null" ] && [ "$$TOKEN" != "" ]; then \
		echo "✅ Login successful, token: $${TOKEN:0:20}..."; \
		echo "Testing protected endpoint..."; \
		curl -s -H "Authorization: Bearer $$TOKEN" \
			http://127.0.0.1:8080/api/profile | jq '.' || echo "Profile request failed"; \
	else \
		echo "❌ Login failed"; \
	fi

# Kill running server
kill-server:
	@echo "🛑 Stopping Vapor server..."
	@pkill -f "vapor-server" 2>/dev/null || echo "No server process found"
	@echo "✅ Server stopped"

# Clean build artifacts
clean: kill-server
	@echo "🧹 Cleaning build artifacts..."
	swift package clean
	rm -rf .build
	@echo "✅ Clean completed"

# Server logs (if running in background)
logs:
	@if pgrep -f "vapor-server" > /dev/null; then \
		echo "📋 Server is running. Use Ctrl+C to stop watching logs."; \
		tail -f /dev/null; \
	else \
		echo "❌ No server process found"; \
	fi

# Show server status
status:
	@if pgrep -f "vapor-server" > /dev/null; then \
		echo "✅ Vapor server is running"; \
		if curl -s http://127.0.0.1:8080/health > /dev/null 2>&1; then \
			echo "✅ Server is responding on http://127.0.0.1:8080"; \
		else \
			echo "⚠️  Server process exists but not responding"; \
		fi; \
	else \
		echo "❌ Vapor server is not running"; \
	fi

# Run database migrations
migrate:
	@echo "🗄️  Running database migrations..."
	swift run vapor-server migrate --yes
	@echo "✅ Migrations completed"

# Reset database
db-reset:
	@echo "🗑️  Resetting database..."
	@rm -f auth.sqlite3*
	@echo "🗄️  Running migrations..."
	swift run vapor-server migrate --yes
	@echo "✅ Database reset completed"

# Build Docker image
docker-build:
	@echo "🐳 Building Docker image..."
	docker build -f Dockerfile -t vapor-auth-server ..
	@echo "✅ Docker image built: vapor-auth-server"

# Run Docker container
docker-run:
	@echo "🐳 Running Docker container..."
	@if [ -f .env ]; then \
		docker run -p 8080:8080 --env-file .env vapor-auth-server; \
	else \
		echo "⚠️  No .env file found. Running with defaults..."; \
		docker run -p 8080:8080 vapor-auth-server; \
	fi

# Run server in production mode
server-prod: build
	@echo "🚀 Starting server in production mode..."
	swift build -c release
	.build/release/vapor-server serve --env production

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# DigitalOcean Deployment Commands
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# Default environment
ENV ?= staging

# Provision DigitalOcean infrastructure
do-provision:
	@echo "🚀 Provisioning DigitalOcean infrastructure for $(ENV)..."
	@if ! command -v doctl &> /dev/null; then \
		echo "❌ doctl not found. Install with: brew install doctl"; \
		exit 1; \
	fi
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/do-provision.sh
	@./scripts/do-provision.sh $(ENV)

# Deploy application to DigitalOcean
do-deploy:
	@echo "📦 Deploying to DigitalOcean $(ENV)..."
	@if ! command -v doctl &> /dev/null; then \
		echo "❌ doctl not found. Install with: brew install doctl"; \
		exit 1; \
	fi
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@if ! command -v docker &> /dev/null; then \
		echo "❌ Docker not found. Install from: https://docker.com"; \
		exit 1; \
	fi
	@chmod +x scripts/do-deploy.sh
	@./scripts/do-deploy.sh $(ENV)

# Sync secrets from 1Password to local cache file
do-sync-secrets:
	@echo "🔄 Syncing secrets from 1Password for $(ENV)..."
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/do-sync-secrets.sh
	@./scripts/do-sync-secrets.sh $(ENV)

# Teardown DigitalOcean infrastructure
do-teardown:
	@echo "🗑️  Tearing down DigitalOcean infrastructure for $(ENV)..."
	@if ! command -v doctl &> /dev/null; then \
		echo "❌ doctl not found. Install with: brew install doctl"; \
		exit 1; \
	fi
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/do-teardown.sh
	@./scripts/do-teardown.sh $(ENV)

# Check deployment status
do-status:
	@echo "📊 Checking deployment status for $(ENV)..."
	@if ! command -v doctl &> /dev/null; then \
		echo "❌ doctl not found. Install with: brew install doctl"; \
		exit 1; \
	fi
	@echo ""
	@echo "📍 Droplets:"
	@doctl compute droplet list --tag-name authkit-$(ENV) || echo "No droplets found"
	@echo ""
	@echo "🗄️  Databases:"
	@doctl databases list | grep "authkit-.*-$(ENV)" || echo "No databases found"
	@echo ""
	@echo "🔥 Firewalls:"
	@doctl compute firewall list | grep "authkit-$(ENV)-fw" || echo "No firewalls found"

# View container logs
do-logs:
	@echo "📋 Fetching logs from $(ENV)..."
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/do-logs.sh
	@./scripts/do-logs.sh $(ENV) $(FOLLOW)

# Follow logs (use: make do-logs ENV=staging FOLLOW=follow)
do-logs-follow:
	@make do-logs ENV=$(ENV) FOLLOW=follow

# SSH to droplet
do-ssh:
	@echo "🔐 SSH into $(ENV) droplet..."
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/do-ssh.sh
	@./scripts/do-ssh.sh $(ENV)

# Quick deployment workflow (provision + deploy)
do-quick-deploy: do-provision do-deploy
	@echo "✅ Quick deployment complete for $(ENV)!"

# Show 1Password template
do-1password-template:
	@chmod +x scripts/1password-template.sh
	@./scripts/1password-template.sh $(ENV)

# Set up SSL certificates on droplet
# Usage: make do-ssl-setup ENV=staging DOMAIN=api.example.com EMAIL=admin@example.com
DOMAIN ?=
EMAIL ?=
do-ssl-setup:
	@if [ -z "$(DOMAIN)" ]; then \
		echo "❌ DOMAIN is required. Usage: make do-ssl-setup ENV=$(ENV) DOMAIN=api.example.com"; \
		exit 1; \
	fi
	@echo "🔐 Setting up SSL for $(DOMAIN) on $(ENV)..."
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/do-ssh.sh scripts/ssl-setup.sh
	@DROPLET_IP=$$(op item get authkit-$(ENV) --vault AuthKit --fields DROPLET_IP 2>/dev/null); \
	SSH_KEY=$$(op item get authkit-$(ENV) --vault AuthKit --fields SSH_PRIVATE_KEY 2>/dev/null); \
	if [ -z "$$DROPLET_IP" ] || [ -z "$$SSH_KEY" ]; then \
		echo "❌ Could not retrieve droplet info from 1Password"; \
		exit 1; \
	fi; \
	echo "$$SSH_KEY" > /tmp/authkit-ssh-key-$(ENV); \
	chmod 600 /tmp/authkit-ssh-key-$(ENV); \
	echo "📤 Copying SSL setup script to droplet..."; \
	scp -i /tmp/authkit-ssh-key-$(ENV) -o StrictHostKeyChecking=no \
		scripts/ssl-setup.sh root@$$DROPLET_IP:/app/scripts/ 2>/dev/null; \
	echo "🔧 Running SSL setup on droplet..."; \
	ssh -i /tmp/authkit-ssh-key-$(ENV) -o StrictHostKeyChecking=no root@$$DROPLET_IP \
		"chmod +x /app/scripts/ssl-setup.sh && /app/scripts/ssl-setup.sh $(DOMAIN) $(EMAIL)"; \
	rm -f /tmp/authkit-ssh-key-$(ENV); \
	echo "✅ SSL setup complete for $(DOMAIN)"

# Set up database user permissions
# Usage: make do-db-setup ENV=staging
do-db-setup:
	@echo "🗄️  Setting up database permissions for $(ENV)..."
	@if ! command -v op &> /dev/null; then \
		echo "❌ 1Password CLI not found. Install with: brew install 1password-cli"; \
		exit 1; \
	fi
	@chmod +x scripts/db-setup-user.sh
	@./scripts/db-setup-user.sh $(ENV)