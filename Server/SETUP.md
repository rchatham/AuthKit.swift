# Vapor Authentication Server Setup Guide

A production-ready authentication server built with Vapor 4, featuring JWT authentication, database support, rate limiting, and comprehensive security features.

## Table of Contents
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Database Setup](#database-setup)
- [Running the Server](#running-the-server)
- [Testing](#testing)
- [API Endpoints](#api-endpoints)
- [Production Deployment](#production-deployment)
- [Troubleshooting](#troubleshooting)

## Prerequisites

- Swift 5.9 or later
- macOS 13.0+ (for development)
- PostgreSQL (for production)
- Docker (optional, for containerized deployment)

## Quick Start

1. **Clone and navigate to the project:**
   ```bash
   cd Examples/VaporAuthExample
   ```

2. **Build the project:**
   ```bash
   swift build
   ```

3. **Run the server:**
   ```bash
   swift run vapor-server
   ```

   The server will start on `http://127.0.0.1:8080`

4. **Test the server:**
   ```bash
   # Basic health check
   curl http://127.0.0.1:8080/health
   
   # Run comprehensive tests
   ./test_server.sh
   ```

## Configuration

### Environment Variables

The server can be configured using the following environment variables:

#### Server Configuration
- `SERVER_HOST` - Server hostname (default: `127.0.0.1`)
- `SERVER_PORT` - Server port (default: `8080`)
- `VAPOR_ENV` - Environment: `development`, `testing`, or `production`

#### Database Configuration
- `DATABASE_URL` - PostgreSQL connection URL (production only)
- `DB_HOST` - Database host (default: `localhost`)
- `DB_PORT` - Database port (default: `5432`)
- `DB_NAME` - Database name (default: `auth_production`)
- `DB_USERNAME` - Database username (default: `postgres`)
- `DB_PASSWORD` - Database password

#### Security Configuration
- `JWT_SECRET` - JWT signing key. **Required in every environment except development.**
  The server refuses to start when it is missing, blank, shorter than 32 characters,
  or a known placeholder such as the examples that used to appear in this guide.
  In development an unset secret falls back to a built-in default with a warning.
  Generate one with `openssl rand -base64 48`.
- `SESSION_SECRET` - Session encryption key
- `ROTATE_REFRESH_TOKENS` - Enable refresh token rotation (`true`/`false`)

#### Email Configuration
- `SMTP_HOST` - SMTP server hostname
- `SMTP_PORT` - SMTP server port
- `SMTP_USERNAME` - SMTP username
- `SMTP_PASSWORD` - SMTP password
- `SMTP_FROM_EMAIL` - Sender email address
- `SMTP_FROM_NAME` - Sender name
- `BASE_URL` - Base URL for email links (e.g., `https://api.example.com`)

#### CORS Configuration
- `CORS_ALLOWED_ORIGINS` - Comma-separated list of allowed origins

### Example Configuration

**Development (.env file):**
```bash
SERVER_HOST=127.0.0.1
SERVER_PORT=8080
# JWT_SECRET may be left unset in development; a default is used with a warning.
CORS_ALLOWED_ORIGINS=http://localhost:3000,http://localhost:5173
```

**Production:**
```bash
export VAPOR_ENV=production
export DATABASE_URL=postgresql://user:pass@host:5432/dbname
export JWT_SECRET="$(openssl rand -base64 48)"   # store it; do not regenerate on each start
export CORS_ALLOWED_ORIGINS=https://app.example.com
export SMTP_HOST=smtp.sendgrid.net
export SMTP_PORT=587
export SMTP_USERNAME=apikey
export SMTP_PASSWORD=your-sendgrid-api-key
export SMTP_FROM_EMAIL=noreply@example.com
export SMTP_FROM_NAME="Example App"
export BASE_URL=https://api.example.com
```

## Database Setup

### Development (SQLite)
The server automatically uses SQLite in development mode. The database file (`db.sqlite`) is created automatically when the server starts.

### Production (PostgreSQL)

1. **Install PostgreSQL:**
   ```bash
   # macOS
   brew install postgresql
   brew services start postgresql
   
   # Ubuntu/Debian
   sudo apt-get install postgresql
   sudo systemctl start postgresql
   ```

2. **Create database:**
   ```sql
   CREATE DATABASE auth_production;
   CREATE USER auth_user WITH ENCRYPTED PASSWORD 'your-password';
   GRANT ALL PRIVILEGES ON DATABASE auth_production TO auth_user;
   ```

3. **Set DATABASE_URL:**
   ```bash
   export DATABASE_URL="postgresql://auth_user:your-password@localhost:5432/auth_production"
   ```

### Migrations
Migrations run automatically when the server starts. To run them manually:

```bash
swift run vapor-server migrate
```

To revert migrations:
```bash
swift run vapor-server migrate --revert
```

## Running the Server

### Development Mode
```bash
# Using Swift
swift run vapor-server

# With environment variables
JWT_SECRET="$(openssl rand -base64 48)" swift run vapor-server

# With custom port
SERVER_PORT=3000 swift run vapor-server
```

### Production Mode
```bash
# Build for release
swift build -c release

# Run with production settings
VAPOR_ENV=production \
DATABASE_URL="postgresql://..." \
JWT_SECRET="your-secure-secret" \
.build/release/vapor-server
```

### Using Docker
Build from the repository root so the Server package can resolve its local AuthKit dependency:

```bash
# Build image
docker build -f Server/Dockerfile -t vapor-auth-server .

# Run container
docker run -p 8080:8080 \
  -e DATABASE_URL="postgresql://..." \
  -e JWT_SECRET="your-secure-secret" \
  vapor-auth-server
```

## Testing

### Test Credentials (Development Only)
- **Admin User:** `admin@example.com` / `admin123`
- **Regular User:** `user@example.com` / `password123`

### Running Tests

1. **Basic functionality test:**
   ```bash
   ./test_basic.sh
   ```

2. **Comprehensive test suite:**
   ```bash
   ./test_server.sh
   ```

3. **Manual testing:**
   ```bash
   # Register a new user
   curl -X POST http://127.0.0.1:8080/auth/register \
     -H "Content-Type: application/json" \
     -d '{"email":"test@example.com","password":"password123","name":"Test User"}'
   
   # Login
   curl -X POST http://127.0.0.1:8080/auth/login \
     -H "Content-Type: application/json" \
     -d '{"username":"test@example.com","password":"password123"}'
   ```

## API Endpoints

### Public Endpoints

#### Authentication
- `POST /auth/register` - Register new user
- `POST /auth/login` - Login user
- `POST /auth/refresh` - Refresh access token
- `GET /auth/verify-email/:token` - Verify email address
- `POST /auth/forgot-password` - Request password reset
- `POST /auth/reset-password` - Reset password with token

#### Legacy Compatibility
- `POST /login` - Login (Ruby server compatible)
- `GET /verify` - Validate token (Ruby server compatible)

#### Health Check
- `GET /health` - Server health status

### Protected Endpoints (Requires Authentication)

#### User Management
- `GET /profile` - Get current user profile
- `POST /logout` - Logout and revoke tokens
- `POST /change-password` - Change password

#### Legacy API
- `GET /api/profile` - Get user profile
- `GET /api/data` - Get protected data
- `POST /api/data` - Create protected data

### Admin Endpoints (Requires Admin Role)

- `GET /admin/users` - List all users (paginated)
- `GET /admin/users/:id` - Get user details
- `PATCH /admin/users/:id` - Update user
- `DELETE /admin/users/:id` - Delete user
- `POST /admin/users/:id/unlock` - Unlock user account
- `POST /admin/users/:id/verify-email` - Manually verify email
- `GET /admin/stats` - System statistics

## Production Deployment

### Security Checklist

- [ ] Set strong `JWT_SECRET` (minimum 32 characters)
- [ ] Use PostgreSQL instead of SQLite
- [ ] Enable HTTPS/TLS
- [ ] Configure proper CORS origins
- [ ] Set up email service for verification
- [ ] Enable refresh token rotation
- [ ] Configure rate limiting appropriately
- [ ] Set up monitoring and logging
- [ ] Use environment variables for secrets
- [ ] Enable security headers

### Systemd Service (Linux)

Create `/etc/systemd/system/vapor-auth.service`:

```ini
[Unit]
Description=Vapor Authentication Server
After=network.target postgresql.service

[Service]
Type=simple
User=vapor
WorkingDirectory=/opt/vapor-auth
ExecStart=/opt/vapor-auth/.build/release/vapor-server
Restart=always
RestartSec=10

# Environment
Environment="VAPOR_ENV=production"
Environment="DATABASE_URL=postgresql://..."
Environment="JWT_SECRET=..."

[Install]
WantedBy=multi-user.target
```

Enable and start:
```bash
sudo systemctl enable vapor-auth
sudo systemctl start vapor-auth
```

### Docker Compose

Use the included `Server/docker-compose.yml`, which builds from the repository root to make the local AuthKit package available. `Server/.env` is optional for building, but set a strong JWT secret before starting containers. For local development, from the repository root (after checking ports 5432 and 8080 are free):

```bash
export JWT_SECRET="$(openssl rand -hex 32)"
docker compose -f Server/docker-compose.yml up --build -d
```

For production, provide real database credentials and secrets through the deployment configuration instead of using the development Compose defaults.

## Troubleshooting

### Common Issues

1. **"JWT_SECRET must be at least 32 characters"**
   - Set a longer JWT secret: `export JWT_SECRET=$(openssl rand -base64 32)`

2. **"error: near ',': syntax error" during migrations**
   - Delete the database file and restart: `rm db.sqlite && swift run vapor-server`

3. **Rate limit errors during testing**
   - Wait 60 seconds between test runs or adjust rate limits in code

4. **"User not authenticated" errors**
   - Ensure you're including the Authorization header: `Authorization: Bearer <token>`

5. **CORS errors in browser**
   - Add your frontend URL to `CORS_ALLOWED_ORIGINS`

### Debug Mode

Enable detailed logging:
```bash
LOG_LEVEL=debug swift run vapor-server
```

### Database Issues

Check migrations status:
```bash
swift run vapor-server migrate --status
```

Reset database (development only):
```bash
rm db.sqlite
swift run vapor-server
```

### Performance Tuning

For production deployments:
- Set `DB_POOL=20` for connection pooling
- Use Redis for rate limiting (requires code modification)
- Enable HTTP/2 support
- Use a reverse proxy (nginx/Caddy) for SSL termination

## Support

For issues or questions:
1. Check the [troubleshooting](#troubleshooting) section
2. Review server logs for detailed error messages
3. Ensure all environment variables are properly set
4. Verify database connectivity and migrations