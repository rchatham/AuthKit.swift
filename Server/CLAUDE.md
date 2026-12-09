# Server/CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with the AuthKit Vapor server.

## Overview

The AuthKit Vapor server is a production-ready authentication server that implements:
- User registration and login with JWT authentication
- Email verification and password reset flows
- Account lockout for brute-force protection
- Rate limiting with Redis
- Token blacklist for immediate JWT revocation
- Admin user management endpoints
- Flexible response mapping for API compatibility

## Quick Start

### Local Development

```bash
# Setup (first time only)
make setup

# Start server
make server

# Run tests
swift test

# Clean build
make clean
```

### Docker (Local)

```bash
# Build Docker image
make docker-build

# Run container
make docker-run
```

## DigitalOcean Deployment

### Prerequisites

- **doctl CLI**: DigitalOcean command-line tool
  ```bash
  brew install doctl
  doctl auth init
  ```

- **1Password CLI**: Secure secret management
  ```bash
  brew install 1password-cli
  eval $(op signin)
  ```

- **Docker**: Container runtime
  ```bash
  # Install from https://docker.com
  ```

### Setup Secrets in 1Password

Before provisioning infrastructure, create the required secrets in 1Password:

```bash
# View the secret template
make do-1password-template ENV=staging

# Create 1Password vault (if needed)
op vault create AuthKit

# Create secrets item
op item create \
  --category=server \
  --title="authkit-staging" \
  --vault="AuthKit" \
  "JWT_SECRET=$(openssl rand -base64 48)" \
  "SMTP_HOST=smtp.sendgrid.net" \
  "SMTP_PORT=587" \
  "SMTP_USERNAME=apikey" \
  "SMTP_PASSWORD=YOUR_SENDGRID_API_KEY" \
  "SMTP_FROM_EMAIL=noreply@yourdomain.com" \
  "SMTP_FROM_NAME=Auth Server" \
  "CORS_ALLOWED_ORIGINS=https://app.yourdomain.com"
```

### Deployment Workflow

#### 1. Provision Infrastructure (One-Time)

Creates droplet, PostgreSQL database, and Redis:

```bash
make do-provision ENV=staging
```

This will:
- Create a Ubuntu droplet with Docker pre-installed
- Create managed PostgreSQL database (with automatic backups)
- Create managed Redis instance (for rate limiting and token blacklist)
- Configure firewall rules (ports 22, 80, 443, 8080)
- Generate and store SSH keys in 1Password
- Store all connection details in 1Password

**Time:** ~10-15 minutes (database provisioning takes longest)

**Cost:** ~$36/month for staging (see .env.do.example for details)

#### 2. Deploy Application

Builds and deploys the Docker container to the droplet:

```bash
make do-deploy ENV=staging
```

This will:
- Fetch secrets from 1Password
- Build Docker image locally
- Transfer image to droplet via SSH
- Start container with environment variables
- Run database migrations
- Verify health check

**Time:** ~5-10 minutes (depends on image size and connection speed)

#### 3. Verify Deployment

```bash
# Check infrastructure status
make do-status ENV=staging

# View application logs
make do-logs ENV=staging

# Follow logs in real-time
make do-logs ENV=staging FOLLOW=follow

# SSH to server
make do-ssh ENV=staging

# Test health endpoint
curl http://<droplet-ip>:8080/health
```

#### 4. Quick Deployment (Provision + Deploy)

For new environments:

```bash
make do-quick-deploy ENV=staging
```

#### 5. Teardown Infrastructure

**WARNING:** This permanently deletes all resources and data!

```bash
make do-teardown ENV=staging
```

### Available Makefile Commands

| Command | Description |
|---------|-------------|
| `make do-provision ENV=<env>` | Create DigitalOcean infrastructure |
| `make do-deploy ENV=<env>` | Deploy application to droplet |
| `make do-teardown ENV=<env>` | Destroy all resources (DESTRUCTIVE) |
| `make do-status ENV=<env>` | Check deployment status |
| `make do-logs ENV=<env>` | View container logs |
| `make do-logs ENV=<env> FOLLOW=follow` | Follow logs in real-time |
| `make do-ssh ENV=<env>` | SSH to droplet |
| `make do-quick-deploy ENV=<env>` | Provision + deploy |
| `make do-1password-template ENV=<env>` | Show secret structure |

### Environment Variables

Secrets are stored in 1Password vault `AuthKit` under item `authkit-<environment>`.

**Auto-Generated (by provisioning):**
- `DO_DROPLET_ID` - Droplet UUID
- `DO_DB_ID` - Database cluster UUID
- `DO_REDIS_ID` - Redis cluster UUID
- `DROPLET_IP` - Public IP address
- `DATABASE_URL` - PostgreSQL connection string
- `REDIS_URL` - Redis connection string
- `SSH_PRIVATE_KEY` - Ed25519 private key
- `SSH_PUBLIC_KEY` - Ed25519 public key

**Required (manual setup):**
- `JWT_SECRET` - JWT signing key (min 32 chars)
- `SMTP_HOST` - Email server hostname
- `SMTP_PORT` - SMTP port (default: 587)
- `SMTP_USERNAME` - SMTP username/API key
- `SMTP_PASSWORD` - SMTP password
- `SMTP_FROM_EMAIL` - Sender email address
- `SMTP_FROM_NAME` - Sender display name

**Optional:**
- `CORS_ALLOWED_ORIGINS` - Allowed origins (comma-separated)
- `BASE_URL` - Base URL for email links

### Architecture

```
┌─────────────────┐
│   Application   │
│   (Your App)    │
└────────┬────────┘
         │ HTTP/S
         ▼
┌─────────────────┐      ┌──────────────┐
│  AuthKit Server │◄─────┤  PostgreSQL  │
│  (Docker/8080)  │      │   Database   │
└────────┬────────┘      └──────────────┘
         │
         │ Cache/Rate Limit
         ▼
┌─────────────────┐
│      Redis      │
│   (In-Memory)   │
└─────────────────┘

Infrastructure:
- Droplet: Ubuntu 22.04 with Docker
- Database: Managed PostgreSQL (HA with automated backups)
- Cache: Managed Redis (for rate limiting and token blacklist)
- Secrets: 1Password CLI integration
- Firewall: Ports 22 (SSH), 80 (HTTP), 443 (HTTPS), 8080 (API)
```

### Configuration

Default infrastructure settings can be customized in `.env.do`:

```bash
# Copy template
cp .env.do.example .env.do

# Edit settings
DO_REGION=nyc3
DO_DROPLET_SIZE=s-1vcpu-1gb
DO_DB_SIZE=db-s-1vcpu-1gb
DO_REDIS_SIZE=db-s-1vcpu-1gb
```

### Post-Deployment Tasks

#### Configure DNS

Point your domain to the droplet IP:

```bash
# Get droplet IP
op item get authkit-staging --vault AuthKit --fields DROPLET_IP

# Create DNS A record
api.yourdomain.com → <droplet-ip>
```

#### Set up SSL/TLS (HTTPS)

Use Certbot for Let's Encrypt certificates:

```bash
# SSH to droplet
make do-ssh ENV=staging

# Install Certbot
apt-get update
apt-get install -y certbot python3-certbot-nginx nginx

# Configure Nginx reverse proxy
cat > /etc/nginx/sites-available/authkit <<'EOF'
server {
    listen 80;
    server_name api.yourdomain.com;

    location / {
        proxy_pass http://localhost:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
EOF

ln -s /etc/nginx/sites-available/authkit /etc/nginx/sites-enabled/
nginx -t && systemctl reload nginx

# Get SSL certificate
certbot --nginx -d api.yourdomain.com
```

#### Enable Monitoring

DigitalOcean provides built-in monitoring (enabled by default):

```bash
# View metrics in DigitalOcean dashboard
open "https://cloud.digitalocean.com/droplets"

# Or via CLI
doctl monitoring alert list
```

## Troubleshooting

### Deployment Issues

**Health check fails:**
```bash
# Check container logs
make do-logs ENV=staging

# Check if container is running
make do-ssh ENV=staging
docker ps
docker logs authkit-staging

# Restart container
docker restart authkit-staging
```

**Database connection errors:**
```bash
# Verify DATABASE_URL in 1Password
op item get authkit-staging --vault AuthKit --fields DATABASE_URL

# Check database firewall allows droplet
doctl databases firewalls list <db-id>

# Test connection from droplet
make do-ssh ENV=staging
apt-get install -y postgresql-client
psql "$DATABASE_URL"
```

**SSH connection fails:**
```bash
# Verify droplet is running
doctl compute droplet list

# Check firewall rules
doctl compute firewall list

# Get SSH key from 1Password
op item get authkit-staging --vault AuthKit --fields SSH_PRIVATE_KEY > key.pem
chmod 600 key.pem
ssh -i key.pem root@<droplet-ip>
```

### Performance Optimization

**Slow API responses:**
- Check Redis connection (rate limiting fallback to database is slower)
- Increase droplet size: `DO_DROPLET_SIZE=s-2vcpu-2gb`
- Enable connection pooling (already configured)

**Database query performance:**
- Increase database size: `DO_DB_SIZE=db-s-2vcpu-4gb`
- Review slow query logs
- Add database indexes as needed

**High memory usage:**
- Increase droplet RAM
- Review application logs for memory leaks
- Restart container periodically (if needed)

## Security Considerations

### Best Practices

- ✅ **Separate environments:** Different JWT_SECRET for staging/production
- ✅ **Rotate secrets:** Change JWT_SECRET regularly (requires user re-login)
- ✅ **Never commit secrets:** All secrets in 1Password
- ✅ **Use SMTP API keys:** Avoid username/password when possible
- ✅ **Enable 2FA:** On SMTP provider and DigitalOcean account
- ✅ **Restrict CORS:** Set to actual frontend domains
- ✅ **HTTPS in production:** Use Certbot/Let's Encrypt
- ✅ **Rotate SSH keys:** Periodically regenerate keys
- ✅ **Database access:** Limited to droplet IP (auto-configured)
- ✅ **Rate limiting:** Enabled by default (Redis-backed)
- ✅ **Account lockout:** Enabled by default (5 attempts)
- ✅ **Token blacklist:** Enabled when Redis configured

### Security Checklist

Before going to production:

- [ ] HTTPS configured with valid SSL certificate
- [ ] CORS restricted to production domain
- [ ] JWT_SECRET is strong (min 48 chars, random)
- [ ] SMTP credentials use API keys (not passwords)
- [ ] Database backups enabled (automatic in managed DB)
- [ ] Monitoring/alerting configured
- [ ] SSH keys rotated from defaults
- [ ] Firewall rules reviewed
- [ ] Rate limits tested
- [ ] Account lockout tested
- [ ] Token blacklist tested

## Development Workflow

### Making Changes

1. **Develop locally:**
   ```bash
   make server
   make client
   ```

2. **Run tests:**
   ```bash
   swift test
   ```

3. **Deploy to staging:**
   ```bash
   make do-deploy ENV=staging
   ```

4. **Test in staging:**
   ```bash
   # Get staging URL
   op item get authkit-staging --vault AuthKit --fields DROPLET_IP

   # Test endpoints
   curl http://<staging-ip>:8080/health
   ```

5. **Deploy to production:**
   ```bash
   make do-deploy ENV=production
   ```

### Rollback

To rollback a deployment:

```bash
# SSH to droplet
make do-ssh ENV=production

# List Docker images
docker images | grep authkit

# Restart with previous image
docker stop authkit-production
docker rm authkit-production
docker run -d --name authkit-production \
  --restart unless-stopped \
  -p 8080:8080 \
  -e VAPOR_ENV=production \
  ...  # (same env vars as before)
  authkit-server:<previous-tag>
```

## Cost Optimization

### Tips for Reducing Costs

1. **Use smaller droplets for staging:** `s-1vcpu-512mb` ($4/mo)
2. **Share Redis:** Use same Redis for staging/production (different databases)
3. **Snapshot instead of running:** Take snapshots of staging, destroy when not in use
4. **Use reserved instances:** Commit to 1-3 years for ~30% discount
5. **Monitor bandwidth:** First 1TB/mo is free per droplet
6. **Disable backups:** For staging (not recommended for production)

### Typical Costs

**Minimum (staging):**
- Droplet: $4/mo (s-1vcpu-512mb)
- Database: $15/mo (db-s-1vcpu-1gb)
- Redis: $15/mo (db-s-1vcpu-1gb)
- **Total: ~$34/mo**

**Recommended (production):**
- Droplet: $18/mo (s-2vcpu-2gb)
- Database: $30/mo (db-s-1vcpu-2gb)
- Redis: $15/mo (db-s-1vcpu-1gb)
- Load Balancer: $12/mo (optional)
- **Total: ~$63-75/mo**

## Additional Resources

- [DigitalOcean Documentation](https://docs.digitalocean.com/)
- [doctl Reference](https://docs.digitalocean.com/reference/doctl/)
- [1Password CLI](https://developer.1password.com/docs/cli/)
- [Vapor Documentation](https://docs.vapor.codes/)
- [AuthKit.swift README](../README.md)
