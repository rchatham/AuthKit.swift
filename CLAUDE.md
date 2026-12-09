# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 🚀 Ongoing Improvement Project

**IMPORTANT:** AuthKit.swift is undergoing a major improvement project to achieve feature parity with the original AuthKit while maintaining its superior modern architecture.

**See:** `AUTHKIT_IMPROVEMENTS.md` for comprehensive documentation.

**Quick Status:**
- **Progress:** 100% (All phases complete)
- **Bizy Goal:** #8 - Complete AuthKit.swift feature parity
- **Current Phase:** Complete
- **Test Coverage:** 201/201 passing (100%)

**Before starting new work:**
1. Read `AUTHKIT_IMPROVEMENTS.md` for current state
2. Check Bizy tasks: `bizy task list -g 8`
3. Follow TDD approach with tests first
4. Update progress in AUTHKIT_IMPROVEMENTS.md
5. Mark Bizy tasks complete when done

**Key Recent Additions:**
- ✅ Flexible Response Mapping System - supports ANY API response structure with dot-notation paths
- ✅ iOS 13+ platform support with URLSession compatibility layer
- ✅ URLProtocol integration for global request interception
- ✅ JWT parsing utilities for token inspection
- ✅ Enhanced error types with HTTP status mapping
- ✅ Convenience authenticated request methods
- ✅ **AuthKitServer** - Framework-agnostic server-side authentication library
- ✅ **Server/** - Production-ready Vapor authentication server

## Server Directory

The `Server/` directory contains:
- **AuthKitServer**: Framework-agnostic authentication library (no dependencies)
- **VaporServer**: Production Vapor server using AuthKitServer

### Server Commands
```bash
# Build server
swift build --package-path Server

# Run server
swift run --package-path Server vapor-server

# Run tests
swift test --package-path Server

# Run AuthKitServer tests only
swift test --package-path Server --filter AuthKitServerTests
```

### AuthKitServer Library
The `AuthKitServer` library provides reusable authentication utilities. Its sources
live in `Server/Sources/AuthKitServer`, but the library is a product of the **root**
package, so another server can depend on it without pulling in Vapor:
`.product(name: "AuthKitServer", package: "authkit.swift")`. Its tests still run
from the Server package.
- `TokenGenerator` - Cryptographically secure token generation
- `PasswordValidator` - Configurable password validation rules
- `AccountLockout` - Account lockout logic and state
- `JWTSecretPolicy` - Rejects missing, placeholder and weak JWT signing secrets outside development
- `AuthServerConfig` - Centralized server configuration
- `AuthUser` protocol - User model requirements
- Service protocols: `TokenService`, `EmailServiceProtocol`, `RateLimiter`

## Common Commands

### Testing
- **Run all tests**: `swift test`
- **Run tests with verbose output**: `swift test --verbose`
- **Build and test**: `swift build && swift test`

### Building
- **Build project**: `swift build`
- **Build for release**: `swift build -c release`

### Package Management
- **Resolve dependencies**: `swift package resolve`
- **Update dependencies**: `swift package update`
- **Generate Xcode project**: `swift package generate-xcodeproj`

### Server Deployment (DigitalOcean)

Deploy the Vapor authentication server to DigitalOcean with automated provisioning:

```bash
cd Server

# Prerequisites: Install doctl and 1Password CLI
brew install doctl 1password-cli
doctl auth init
eval $(op signin)

# 1. Set up secrets in 1Password
make do-1password-template ENV=staging  # View required secrets
# Create 1Password item with secrets (JWT_SECRET, SMTP, etc.)

# 2. Provision infrastructure (droplet, database, Redis)
make do-provision ENV=staging           # Takes ~10-15 minutes

# 3. Deploy application
make do-deploy ENV=staging              # Builds and deploys container

# 4. Manage deployment
make do-status ENV=staging              # Check infrastructure status
make do-logs ENV=staging                # View application logs
make do-ssh ENV=staging                 # SSH to server

# 5. Teardown (cleanup)
make do-teardown ENV=staging            # Destroy all resources
```

**See `Server/CLAUDE.md` for complete deployment documentation.**

**Quick deployment** (provision + deploy):
```bash
cd Server
make do-quick-deploy ENV=staging
```

**Cost:** ~$36/month for staging, ~$63/month for production (includes droplet, managed PostgreSQL, and managed Redis)

## Architecture Overview

AuthKit is a Swift authentication library with a modular, protocol-based architecture designed for flexibility and testability.

### Core Components

**AuthClient** (`Sources/AuthKit/Client/AuthClient.swift`)
- The main interface for authentication operations
- Supports standard OAuth 2.0 response format by default
- Custom response formats supported via ResponseMappingConfiguration
- Handles login, register, refresh, logout, and profile operations

**AuthManager** (`Sources/AuthKit/Manager/AuthManager.swift`) 
- High-level state management layer with Combine support
- Manages authentication state (unauthenticated/authenticated/loading)
- Handles token storage and automatic validation/refresh
- Uses `@MainActor` for UI thread safety

**Network Abstraction** (`Sources/AuthKit/Network/`)
- `NetworkClient` protocol enables dependency injection and testing
- `URLSessionNetworkClient` provides the default HTTP implementation
- Supports custom headers, methods, and JSON encoding/decoding

**Token Storage** (`Sources/AuthKit/Storage/`)
- `TokenStorage` protocol abstracts persistent storage
- `KeychainTokenStorage` provides secure keychain-based storage
- Used by AuthManager for automatic token persistence

### Custom Response Format Support

The library supports custom API response formats via ResponseMappingConfiguration:

- **ResponseMappingConfiguration**: Configure paths to extract tokens from any JSON structure
- **Dot-notation paths**: Extract values from nested responses (e.g., `data.user.token`)
- **Predefined mappings**: `.standardOAuth` and `.nestedData` for common formats

### Configuration

**AuthConfig** (`Sources/AuthKit/Models/AuthConfig.swift`)
- Contains base URL, endpoint configuration, and optional response mapping
- `AuthEndpoints.default` provides standard OAuth paths (`/auth/*`)
- Custom endpoints can be configured for any API structure

### Testing Strategy

The codebase uses XCTest with a comprehensive mock network client. Tests cover:
- Standard OAuth format responses
- Custom response mapping
- Error handling and edge cases
- Profile and admin user functionality
- JWT parsing
- Convenience request methods

When adding tests, use the `MockNetworkClient` class which supports setting response types and simulating various error conditions.

**Test Server Configuration**: For integration tests against auth.reidchatham.com, use `TestServerConfiguration` in the test files which provides the correct endpoints and response mapping.