# Vapor Auth Server

A production-ready authentication server built with Vapor 4, featuring JWT authentication, database persistence, email verification, and comprehensive security features.

## Features

### Core Authentication
- **JWT-based authentication** with configurable expiration
- **User registration** with email verification
- **Password reset** via email tokens
- **Refresh tokens** for extended sessions
- **OAuth2-compliant token endpoint** (API v2)

### Security Features
- **Password strength validation** (uppercase, lowercase, numbers, special characters)
- **Account lockout** after failed login attempts
- **Rate limiting** on authentication endpoints
- **CORS support** with configurable origins
- **Security headers** (XSS, CSRF, clickjacking protection)
- **Input sanitization** and validation

### Database Support
- **Fluent ORM** with migrations
- **PostgreSQL** for production
- **SQLite** for development
- **Automatic migrations** in development mode

### Admin Features
- Admin user management
- User listing with search and filters
- Grant/revoke admin privileges
- Unlock locked accounts
- Server metrics and monitoring

### Email Features
- Email verification for new accounts
- Password reset emails
- SMTP configuration support
- HTML and plain text email templates

## Quick Start

### Development Setup

1. **Install dependencies:**
   ```bash
   swift package resolve
   ```

2. **Run the server:**
   ```bash
   swift run vapor-server
   ```

   The server will start on `http://127.0.0.1:8080` with an in-memory SQLite database.

3. **Test credentials (development only):**
   - Regular user: `user@example.com` / `password123`
   - Admin user: `admin@example.com` / `password123`

### Environment Variables

Create a `.env` file in the project root:

```env
# JWT Configuration
JWT_SECRET=<output of: openssl rand -base64 48>

# Database Configuration (Production)
DATABASE_URL=postgres://user:password@host:5432/dbname
# Or individual settings:
DB_HOST=localhost
DB_PORT=5432
DB_NAME=auth_production
DB_USERNAME=postgres
DB_PASSWORD=yourpassword

# Email Configuration
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=your-email@gmail.com
SMTP_PASSWORD=your-app-password
SMTP_TLS=true
FROM_EMAIL=noreply@yourdomain.com
FRONTEND_URL=https://yourdomain.com

# CORS Configuration
CORS_ALLOWED_ORIGINS=http://localhost:3000,https://yourdomain.com

# Security Configuration
MAX_FAILED_ATTEMPTS=8
LOCKOUT_DURATION_MINUTES=15
ACCESS_TOKEN_DURATION_SECONDS=3600
REFRESH_TOKEN_DURATION_DAYS=30
```

## API Endpoints

### Public Endpoints

#### Health Check
```bash
GET /health
```

#### Register
```bash
POST /auth/register
Content-Type: application/json

{
  "username": "newuser",
  "email": "newuser@example.com",
  "password": "SecurePass123!"
}
```

#### Login
```bash
POST /auth/login
Content-Type: application/json

{
  "username": "user@example.com",
  "password": "password123"
}
```

Response (v1):
```json
{
  "token": "eyJ...",
  "userId": "550e8400-e29b-41d4-a716-446655440000"
}
```

Response (v2 with `X-API-Version: 2`):
```json
{
  "accessToken": "eyJ...",
  "tokenType": "Bearer",
  "expiresIn": 3600,
  "refreshToken": "abc123...",
  "scope": "read write"
}
```

#### Verify Token
```bash
GET /auth/verify
Authorization: Bearer <token>
```

### Protected Endpoints

All protected endpoints require the `Authorization: Bearer <token>` header.

#### Get Profile
```bash
GET /auth/profile
Authorization: Bearer <token>
```

#### Refresh Token
```bash
POST /auth/refresh
Authorization: Bearer <token>
```

#### Logout
```bash
POST /auth/logout
Authorization: Bearer <token>
```

### Admin Endpoints

Admin endpoints require a valid JWT token from an admin user.

#### List Users
```bash
GET /admin/users?page=1&per=20&search=john&emailVerified=true
Authorization: Bearer <admin-token>
```

#### Make User Admin
```bash
POST /admin/users/:userId/make-admin
Authorization: Bearer <admin-token>
```

#### Get Server Metrics
```bash
GET /admin/metrics
Authorization: Bearer <admin-token>
```

## Database Migrations

### Run Migrations
```bash
swift run vapor-server migrate
```

### Revert Migrations
```bash
swift run vapor-server migrate --revert
```

### Create New Migration
```swift
import Fluent

struct CreateNewTable: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("new_table")
            .id()
            .field("name", .string, .required)
            .create()
    }
    
    func revert(on database: Database) async throws {
        try await database.schema("new_table").delete()
    }
}
```

## Production Deployment

### Using Docker

Build the supplied `Server/Dockerfile` from the repository root so SwiftPM can access both the root AuthKit package and the Server package:

```bash
docker build -f Server/Dockerfile -t vapor-auth-server .
```

Alternatively, run `make docker-build` from `Server/`. For a local container, supply a `Server/.env` with appropriate secrets and confirm port 8080 is free before starting it:

```bash
docker run -p 8080:8080 --env-file Server/.env vapor-auth-server
```

### Using systemd (Linux)

Create `/etc/systemd/system/vapor-auth.service`:
```ini
[Unit]
Description=Vapor Auth Server
After=network.target

[Service]
Type=simple
User=www-data
WorkingDirectory=/opt/vapor-auth
ExecStart=/opt/vapor-auth/vapor-server serve --env production
Restart=always
EnvironmentFile=/opt/vapor-auth/.env

[Install]
WantedBy=multi-user.target
```

Enable and start:
```bash
sudo systemctl enable vapor-auth
sudo systemctl start vapor-auth
```

## Security Considerations

1. **Always use HTTPS in production** - Set up a reverse proxy (nginx/Apache) with SSL
2. **Use strong JWT secrets** - Generate with `openssl rand -base64 32`
3. **Configure CORS properly** - Only allow trusted origins
4. **Set up rate limiting** - Protect against brute force attacks
5. **Enable email verification** - Verify user email addresses
6. **Monitor failed login attempts** - Check logs for suspicious activity
7. **Keep dependencies updated** - Regularly update Vapor and packages

## Testing

### Run Tests
```bash
swift test
```

### Test with cURL

Register a new user:
```bash
curl -X POST http://localhost:8080/auth/register \
  -H "Content-Type: application/json" \
  -d '{"username":"testuser","email":"test@example.com","password":"TestPass123!"}'
```

Login:
```bash
curl -X POST http://localhost:8080/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"test@example.com","password":"TestPass123!"}'
```

Access protected endpoint:
```bash
curl http://localhost:8080/auth/profile \
  -H "Authorization: Bearer <your-token-here>"
```

## Troubleshooting

### Database Connection Issues
- Check `DATABASE_URL` or individual database settings
- Ensure PostgreSQL is running for production
- Check database permissions

### Email Not Sending
- Verify SMTP settings
- Check firewall rules for SMTP port
- Enable "Less secure app access" for Gmail
- Use app-specific passwords for Gmail

### JWT Validation Errors
- Ensure `JWT_SECRET` is the same across deployments
- Check token expiration
- Verify system time is synchronized

### CORS Issues
- Add your frontend URL to `CORS_ALLOWED_ORIGINS`
- Check browser console for specific CORS errors
- Ensure preflight requests are handled

## License

This project is part of the AuthKit.swift examples and follows the same license terms.