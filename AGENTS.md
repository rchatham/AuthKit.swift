# AGENTS.md — AuthKit.swift

Guidance for agentic coding agents working in this repository.

---

## Repository Layout

```
Sources/AuthKit/        # Client library (zero external dependencies)
  Client/               # AuthClient + ServerDiscovery
  Manager/              # AuthManager (ObservableObject, @MainActor)
  Models/               # AuthConfig, AuthToken, AuthError, etc.
  Network/              # NetworkClient protocol + URLSession impl
  Storage/              # TokenStorage protocol + Keychain impl
  JWT/                  # JWTParser utilities
Tests/AuthKitTests/     # XCTest suite for client library
Server/                 # Separate Swift package
  Sources/AuthKitServer/  # Framework-agnostic auth utilities (no deps)
  Sources/VaporServer/    # Production Vapor HTTP server
  Tests/                  # Server test suite
Examples/               # CLI and iOS example apps (read-only reference)
docs/                   # API reference and usage guides
```

---

## Build & Test Commands

### Client Library

```bash
# Build
swift build

# Run all tests (parallel)
swift test --parallel

# Run a single test class
swift test --filter AuthClientTests

# Run a single test method
swift test --filter AuthClientTests/testLoginWithStandardOAuthFormat

# Verbose output
swift test --verbose

# Build for release
swift build -c release
```

### Server Package

```bash
# Build
swift build --package-path Server

# Run all server tests
swift test --package-path Server --parallel

# Run a specific server test class
swift test --package-path Server --filter AuthKitServerTests

# Run a single server test method
swift test --package-path Server --filter AuthKitServerTests/testTokenLength

# Run only AuthKitServer library tests (no Vapor dependency)
swift test --package-path Server --filter AuthKitServerTests

# Run the Vapor server locally
swift run --package-path Server vapor-server
```

### Combined (via Makefile)

```bash
make test          # runs client + server tests in parallel
make build         # builds both packages
make clean         # cleans both packages and Docker artifacts
make test-linux    # runs tests in Docker (Linux parity check)
```

### Server Local Dev

```bash
cd Server
make setup         # first-time local setup
make server        # run Vapor server
make docker-build  # build Docker image
make docker-run    # run containerised server
```

---

## No Linter / Formatter

There is no `.swiftlint.yml` or `.swiftformat` config. Style is enforced by convention only (see guidelines below). Do not add linting/formatting tools without explicit instruction.

---

## Code Style Guidelines

### Imports

- Client library: `import Foundation` only. Zero external dependencies are a hard constraint.
- UI targets: `import SwiftUI` / `import Combine` as needed.
- Server code: import only the frameworks listed in `Server/Package.swift` (Vapor, Fluent, JWT, Redis, Swift-SMTP).
- Always place `import` statements at the top of the file, sorted alphabetically.
- Use `@testable import AuthKit` (or `AuthKitServer`) in test files.

### Naming Conventions

- Types (classes, structs, enums, protocols): `UpperCamelCase`
- Properties, methods, local variables: `lowerCamelCase`
- Enum cases: `lowerCamelCase`
- HTTP method raw values: `ALLCAPS` string (e.g., `"GET"`, `"POST"`)
- Static factory/default values: `.default` naming style (e.g., `AuthEndpoints.default`)
- Protocol names describe capability: `NetworkClient`, `TokenStorage`, `AuthClientProtocol`
- Test helper types use `Mock` prefix: `MockNetworkClient`

### Types & Access Control

- Mark all public API surface `public`; all implementation details `private` or `internal`.
- Use `final class` for all concrete classes unless inheritance is required.
- Prefer `struct` for value types (models, config, requests); use `class` only when reference semantics are needed.
- Conform models to `Codable`, `Equatable`, and `Sendable` where appropriate.
- Use explicit `CodingKeys` enums whenever JSON keys differ from Swift property names.
- Always annotate availability: `@available(iOS 13.0, macOS 10.15, *)` on types using Combine or async/await APIs.

### Formatting

- Use 4-space indentation (spaces, not tabs).
- Group related members with `// MARK: - Section Name` comments.
- Place protocols before their concrete implementations within the same file.
- Place `private` inner types (helper structs, enums) at file scope, not nested, unless scoping is important.
- Use extensions on a type (e.g., `extension AuthClient`) to group private helper methods.

### Concurrency

- All network methods must be `async throws` — no completion-handler-based APIs.
- All state-mutating methods on `AuthManager` must be `@MainActor`.
- Use `Task { }` + `await MainActor.run { }` to dispatch background work back to the main actor.
- Do not use `DispatchQueue` directly; prefer Swift concurrency primitives.

### Error Handling

- All library errors must be `AuthError` enum cases — do not throw raw `NSError` or `URLError`.
- Use `guard let x = ... else { throw AuthError.invalidURL }` for early exits.
- Wrap unexpected `Error` values: `throw AuthError.networkError(error)`.
- Do not use `try!` or `try?` in production code. `try!` is permitted only in test `setUp()`.
- Do not use force-unwrap (`!`) in production code.

### Documentation Comments

- Use triple-slash `///` doc comments on all `public` declarations.
- Include `- Parameter`, `- Returns`, and `- Throws` tags where applicable.
- Include short ` ```swift ``` ` usage examples in doc comments for non-obvious APIs.

---

## Testing Guidelines

- Follow TDD: write the test before implementing the feature.
- All test classes must be `final class SomethingTests: XCTestCase`.
- Use `setUp()` / `tearDown()` for test lifecycle; initialize all fixtures there.
- All test methods that call async code must be `async throws`.
- Use `XCTAssertEqual`, `XCTAssertTrue`, `XCTAssertNil`, etc. Do not use `#expect` (not available on iOS 13).
- Call `XCTFail(...)` inside a `catch` block to surface unexpected errors explicitly.
- Use `MockNetworkClient: NetworkClient` for all unit tests that touch network code.
- Group test methods with `// MARK: - Group Name` and use `extension TestClass` for larger groups.
- Server library tests (`AuthKitServerTests`) are synchronous — `AuthKitServer` utilities are pure value types.
- Integration tests that require a live server are in `TestServerIntegrationTests.swift` and require `auth.reidchatham.com` to be reachable; skip these in CI unless configured.

### Running a Single Test

```bash
# Pattern: swift test --filter <ClassName>/<methodName>
swift test --filter JWTParserTests/testDecodeValidToken
swift test --package-path Server --filter PasswordValidatorTests/testMinLength
```

---

## Architecture Constraints

- **Client library has zero external dependencies.** Do not add any to `Package.swift` targets `AuthKit` or `AuthKitUI`.
- **AuthKitServer has zero external dependencies.** It must remain a pure Swift library usable without Vapor.
- **Protocol-first design.** New capabilities go into a protocol first; concrete implementations conform to it.
- **No force unwraps in production.** Use `guard`, `if let`, or throw an `AuthError`.
- **Flexible response mapping** (`ResponseMappingConfiguration`) supports any JSON structure via dot-notation paths — do not hard-code field names in network parsing logic.
- **Platform targets**: iOS 13+, macOS 10.15+, tvOS 13+, watchOS 6+ for the client library.

---

## Server Deployment

Deployment is managed via DigitalOcean and 1Password. See `Server/CLAUDE.md` for the full runbook.

```bash
cd Server
make do-provision ENV=staging   # provision droplet + DB + Redis (~10-15 min)
make do-deploy ENV=staging       # build and deploy container
make do-status ENV=staging       # check infrastructure status
make do-logs ENV=staging         # tail application logs
make do-teardown ENV=staging     # destroy all resources
```

Secrets are stored in 1Password vault `AuthKit` under item `authkit-<env>`. Never hardcode secrets.

---

## Key Files

| File | Purpose |
|------|---------|
| `Sources/AuthKit/Client/AuthClient.swift` | Main auth operations (login, register, refresh, logout) |
| `Sources/AuthKit/Manager/AuthManager.swift` | Combine-based state management with `@Published` state |
| `Sources/AuthKit/Models/AuthError.swift` | All error cases with HTTP status mapping |
| `Sources/AuthKit/Network/NetworkClient.swift` | Network protocol + URLSession implementation |
| `Sources/AuthKit/Models/ResponseMapping.swift` | Flexible JSON path extraction |
| `Tests/AuthKitTests/AuthClientTests.swift` | Canonical example of test structure |
| `Server/Sources/AuthKitServer/` | Pure Swift auth utilities (no Vapor) |
| `Server/Sources/VaporServer/` | HTTP routes, controllers, middleware |
| `AUTHKIT_IMPROVEMENTS.md` | Current project state and progress tracking |
| `Server/CLAUDE.md` | Server deployment and operations runbook |
