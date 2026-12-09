# AuthCLI - AuthKit Command Line Interface

A comprehensive command-line interface tool that demonstrates all AuthKit features and provides a complete example of integrating with authentication servers.

[![Swift](https://img.shields.io/badge/Swift-5.9+-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/Platform-macOS%20|%20Linux-green.svg)](https://swift.org)

## Features

- 🔐 **Complete Authentication Flow**: Login, registration, logout, and token management
- 🔄 **Token Operations**: Validation, refresh, and status checking
- 👤 **Profile Management**: User profile retrieval and display
- 👑 **Admin Operations**: User listing and management (admin only)
- ⚙️ **Flexible Configuration**: Environment variables or interactive setup
- 🌐 **Ruby Server Support**: Built-in support for Ruby authentication servers
- 📊 **Real-time Status**: Authentication status display and monitoring
- 🎯 **Error Handling**: Comprehensive error messages and recovery

## Quick Start

### Build and Run

```bash
# Navigate to the CLI directory
cd Examples/AuthCLI

# Build the project
swift build

# Run the CLI tool
swift run AuthCLI

# Or build for release
swift build -c release
./.build/release/AuthCLI
```

### Example Usage

```bash
# Start the CLI (will prompt for configuration)
swift run AuthCLI

# Pre-configure with environment variables
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"
swift run AuthCLI

# Full configuration to skip all prompts
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"
export AUTH_INTERACTIVE_CONFIG="false"
swift run AuthCLI
```

## Configuration

The CLI offers flexible configuration through multiple methods:

### 1. Interactive Configuration (Recommended)

By default, the CLI will guide you through configuration:

```
🔐 AuthKit CLI Tool - Configuration
========================================

📡 Server Configuration
-------------------------
Enter your authentication server URL: auth.reidchatham.com
✅ Using server: https://auth.reidchatham.com

🔧 Configuration Complete!
   Server: https://auth.reidchatham.com/api
   Login: /login
   Register: /register
   Refresh: /refresh
   Logout: /logout
   Validate: /verify
   Profile: /profile
   Admin Users: /admin/users
```

### 2. Environment Variables

Skip interactive configuration by setting environment variables:

```bash
# Required: Authentication server URL
export AUTH_SERVER_URL="https://your-auth-server.com/api"

# Optional: Enable manual endpoint configuration
export AUTH_INTERACTIVE_CONFIG="true"

# Optional: Custom endpoint paths (if not using defaults)
export AUTH_LOGIN_PATH="/custom/login"
export AUTH_REGISTER_PATH="/custom/register"
export AUTH_REFRESH_PATH="/custom/refresh"
export AUTH_LOGOUT_PATH="/custom/logout"
export AUTH_VALIDATE_PATH="/custom/verify"
export AUTH_PROFILE_PATH="/custom/profile"
export AUTH_ADMIN_USERS_PATH="/custom/admin/users"
```

### 3. Server Compatibility Presets

The CLI automatically detects and configures for different server types:

#### Ruby Authentication Server (Default)
```bash
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"
# Automatically uses Ruby server endpoints:
# - Login: /login
# - Register: /register
# - Validate: /verify
# - Profile: /profile
# - Admin Users: /admin/users
```

#### Standard OAuth Server
```bash
export AUTH_SERVER_URL="https://oauth.example.com"
export AUTH_INTERACTIVE_CONFIG="true"
# Configure OAuth endpoints:
# - Login: /auth/login
# - Register: /auth/register
# - Validate: /auth/validate
```

## Available Commands

Once started, the CLI provides an interactive prompt with these commands:

| Command | Description | Requires Auth |
|---------|-------------|---------------|
| `help` | Show available commands | ❌ |
| `register` | Register a new user account | ❌ |
| `login` | Login with username/password | ❌ |
| `status` | Show current authentication status | ❌ |
| `validate` | Validate current token | ✅ |
| `verify` | Alias for validate | ✅ |
| `refresh` | Refresh current token | ✅ |
| `profile` | Get user profile information | ✅ |
| `users` | List all users (admin only) | ✅ |
| `logout` | Logout and invalidate token | ✅ |
| `quit` | Exit the application | ❌ |

## Usage Examples

### Complete Authentication Flow

```
🔐 AuthKit CLI Tool
Type 'help' for available commands or 'quit' to exit

authcli> register
Enter username: johndoe
Enter email: john@example.com
Enter password: SecurePassword123!
Enter first name (optional): John
Enter last name (optional): Doe
🔄 Registering...
✅ Registration successful!

authcli> status
✅ Authenticated
   Access Token: eyJhbGciOiJIUzI1NiI...
   Token Type: Bearer
   Expires In: 3600.0 seconds

authcli> profile
🔄 Fetching profile...
✅ Profile retrieved successfully!
   ID: 123
   Username: johndoe
   Email: john@example.com
   Is Admin: false
   Created: 2024-01-15T10:30:00Z

authcli> validate
🔄 Validating token...
✅ Token is valid

authcli> logout
🔄 Logging out...
✅ Logout successful!

authcli> quit
👋 Goodbye!
```

### Admin Operations

```
authcli> login
Enter username: admin@example.com
Enter password: AdminPassword123!
🔄 Logging in...
✅ Login successful!

authcli> users
🔄 Fetching users list...
✅ Users list retrieved successfully!
   Total users: 3

   ID: 1
   Username: admin
   Email: admin@example.com
   Is Admin: true
   Created: 2024-01-01T00:00:00Z
   ------------------------------
   ID: 2
   Username: johndoe
   Email: john@example.com
   Is Admin: false
   Created: 2024-01-15T10:30:00Z
   ------------------------------
   ID: 3
   Username: janedoe
   Email: jane@example.com
   Is Admin: false
   Created: 2024-01-16T14:22:15Z
   ------------------------------
```

### Error Handling Examples

```
authcli> login
Enter username: invaliduser
Enter password: wrongpassword
🔄 Logging in...
❌ Login failed: Invalid credentials

authcli> validate
❌ No token available. Please login first.

authcli> profile
❌ No token available. Please login first.
```

## Configuration Examples

### Ruby Authentication Server

```bash
# Minimal configuration for Ruby server
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"
swift run AuthCLI

# Output:
# ✅ Using AUTH_SERVER_URL from environment: https://auth.reidchatham.com/api
# ✅ Using Ruby auth server endpoints (default)
#    💡 Set AUTH_INTERACTIVE_CONFIG=true to configure endpoints manually
```

### Custom OAuth Server

```bash
# Configure for custom OAuth server with interactive endpoints
export AUTH_SERVER_URL="https://api.myapp.com"
export AUTH_INTERACTIVE_CONFIG="true"
swift run AuthCLI

# Will prompt for each endpoint:
# Login endpoint [default: /auth/login]: /oauth/token
# Register endpoint [default: /auth/register]: /oauth/signup
# ...
```

### Enterprise Setup

```bash
# Full enterprise configuration
export AUTH_SERVER_URL="https://enterprise-auth.company.com/api/v2"
export AUTH_LOGIN_PATH="/sso/authenticate"
export AUTH_REGISTER_PATH="/users/create"
export AUTH_REFRESH_PATH="/tokens/refresh"
export AUTH_LOGOUT_PATH="/sessions/terminate"
export AUTH_VALIDATE_PATH="/tokens/verify"
export AUTH_PROFILE_PATH="/users/me"
export AUTH_ADMIN_USERS_PATH="/admin/users/list"
swift run AuthCLI

# Output:
# ✅ Using AUTH_SERVER_URL from environment: https://enterprise-auth.company.com/api/v2
# ✅ Using endpoint paths from environment variables
```

## Advanced Features

### Token Management

The CLI automatically handles:
- **Token Storage**: Keeps tokens in memory during session
- **Token Validation**: Checks token validity before operations
- **Token Refresh**: Supports both explicit refresh and automatic fallback
- **Token Display**: Shows truncated tokens for security

### Error Recovery

Comprehensive error handling for:
- **Network Issues**: Connection timeouts, DNS failures
- **Authentication Errors**: Invalid credentials, expired tokens
- **Server Errors**: 4xx/5xx HTTP status codes with detailed messages
- **Validation Errors**: Input validation and format checking

### Security Features

- **No Token Persistence**: Tokens are only stored in memory during session
- **Secure Input**: Password input (though visible in CLI for demo purposes)
- **Token Truncation**: Only displays first 20 characters of tokens
- **Automatic Logout**: Clears tokens on logout

## Testing and Development

### Testing Against Live Server

```bash
# Test against the included Ruby auth server
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"
swift run AuthCLI

# Test user registration
authcli> register
Enter username: testuser_$(date +%s)
Enter email: test_$(date +%s)@example.com
Enter password: TestPassword123!
# ... rest of registration flow
```

### Development and Debugging

```bash
# Build with debug information
swift build --configuration debug

# Run with verbose output
swift run AuthCLI 2>&1 | tee authcli.log

# Check build dependencies
swift package show-dependencies
```

## Integration Examples

### Use in Shell Scripts

```bash
#!/bin/bash

# Set up environment
export AUTH_SERVER_URL="https://auth.reidchatham.com/api"

# Run CLI with input from file
echo -e "register\ntestuser\ntest@example.com\npassword123\nTest\nUser\nquit" | swift run AuthCLI

# Or use expect for more complex automation
expect << EOF
spawn swift run AuthCLI
expect "authcli>"
send "login\r"
expect "Enter username:"
send "admin@example.com\r"
expect "Enter password:"
send "adminpass\r"
expect "authcli>"
send "users\r"
expect "authcli>"
send "quit\r"
EOF
```

### Docker Integration

```dockerfile
FROM swift:5.9

WORKDIR /app
COPY . .

RUN swift build -c release

CMD ["./.build/release/AuthCLI"]
```

## Performance and Limits

- **Memory Usage**: Minimal, only stores current token and user input
- **Network Timeouts**: Default URLSession timeouts (60 seconds)
- **Concurrent Operations**: Single-threaded CLI interface
- **Input Limits**: No built-in limits on input length

## Error Codes and Messages

| Error Type | Description | Recovery |
|------------|-------------|----------|
| `❌ Username cannot be empty` | Empty username input | Re-enter username |
| `❌ Login failed: Invalid credentials` | Wrong username/password | Check credentials |
| `❌ No token available. Please login first.` | Operation requires authentication | Login first |
| `❌ Token validation failed: Unauthorized` | Token expired or invalid | Login again |
| `❌ Users request failed: Forbidden` | Insufficient permissions | Use admin account |

## Requirements

- **macOS**: 10.15+ (Catalina or later)
- **Linux**: Ubuntu 18.04+ or equivalent
- **Swift**: 5.9 or later
- **Dependencies**: AuthKit library (automatically resolved)

## Troubleshooting

### Common Issues

**Configuration not working:**
```bash
# Check environment variables
env | grep AUTH_

# Clear environment and try interactive config
unset AUTH_SERVER_URL AUTH_INTERACTIVE_CONFIG
swift run AuthCLI
```

**Build failures:**
```bash
# Clean build artifacts
swift package clean

# Reset package cache
swift package reset

# Update dependencies
swift package update
```

**Network issues:**
```bash
# Test server connectivity
curl -I https://auth.reidchatham.com/api/health

# Check DNS resolution
nslookup auth.reidchatham.com
```

### Getting Help

1. **Check Configuration**: Ensure `AUTH_SERVER_URL` is correct
2. **Test Server**: Verify the auth server is accessible
3. **Check Logs**: Look for error messages in CLI output
4. **Try Interactive**: Use interactive configuration to debug
5. **Reset Environment**: Clear all `AUTH_*` environment variables

## Examples and Templates

See the [main AuthKit repository](../../) for additional examples:
- **SwiftUI App**: Complete iOS/macOS authentication app
- **Vapor Integration**: Server-side Swift authentication
- **Unit Tests**: Testing patterns and mock implementations

## Contributing

This CLI tool serves as both a demonstration and a testing utility for AuthKit. Contributions are welcome:

1. Fork the repository
2. Create a feature branch
3. Add tests for new functionality
4. Ensure all existing tests pass
5. Submit a pull request

## License

AuthCLI is part of the AuthKit project and is available under the MIT license.