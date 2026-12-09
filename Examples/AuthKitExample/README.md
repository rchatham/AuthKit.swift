# AuthKit iOS Example

This example demonstrates how to integrate AuthKit into an iOS application with SwiftUI for authentication functionality.

## Features

- Login and registration UI
- Authentication state management with Combine
- Secure token storage using Keychain
- Automatic token validation and refresh
- Clean SwiftUI interface with loading states

## Setup

### Prerequisites

- iOS 15.0+
- Swift 5.9+
- Xcode 14.0+

### Running the iOS Example

The example includes a complete iOS application in the `AuthKitExample.xcodeproj` file. To run it:

1. Open `AuthKitExample.xcodeproj` in Xcode
2. Select the target device or simulator
3. Click Run (⌘+R)

The app will:
- Show a login/register screen when unauthenticated
- Allow user to enter credentials and authenticate
- Display an authenticated dashboard with token information
- Handle logout and return to login screen

### Running the Command Line Example

This example also includes a command-line executable that tests all core components:

```bash
cd Examples/AuthKitExample
swift run
```

### Building and Testing

```bash
# Build the example
swift build

# Run the example  
swift run

# Test the parent AuthKit project (includes comprehensive test suite)
cd ../..
swift test
```

### SwiftUI Components

The example also includes complete SwiftUI views for iOS authentication that you can integrate into your own projects:

- **AuthViewModel**: Reactive view model with Combine support
- **LoginView**: Email/password input with login/register toggle  
- **DashboardView**: Authenticated user interface with token display
- **ContentView**: Main app coordinator that handles auth state switching

These components are available in the source files and can be copied into your iOS projects.

### Using in Xcode Projects

To integrate the SwiftUI components into an Xcode project:

#### Option 1: Create a new Xcode project

1. Create a new iOS app in Xcode
2. Add AuthKitExample as a local Swift package dependency:
   - File → Add Package Dependencies
   - Choose "Add Local..."
   - Select this AuthKitExample folder
3. In your App.swift file, replace the content with:

```swift
import SwiftUI
import AuthKitExample

@main
struct YourApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

#### Option 2: Use Swift Package Manager

1. Generate an Xcode project for the parent AuthKit:
```bash
cd ../../
swift package generate-xcodeproj
```

2. Open `AuthKit.xcodeproj` in Xcode
3. Add a new iOS target and import AuthKitExample

## Architecture

The example follows MVVM architecture:

- **ContentView**: Main app view that switches between authenticated and unauthenticated states
- **AuthViewModel**: Manages authentication state using AuthManager from AuthKit
- **LoginView**: Handles user login and registration UI
- **DashboardView**: Shows authenticated user information and logout functionality

## Key Components

### AuthViewModel

The view model wraps AuthKit's `AuthManager` and provides:
- Reactive authentication state updates
- Login/register methods
- Error handling
- Loading states

### UI Views

- **LoginView**: Email/password input with toggle between login and register modes
- **DashboardView**: Shows token information and logout functionality
- **LoadingView**: Simple loading indicator during authentication

## Authentication Flow

1. App launches and checks existing token validity
2. If unauthenticated, shows login screen
3. User enters credentials and taps login/register
4. On success, navigates to dashboard
5. Dashboard shows token info and logout option

## Server Compatibility

AuthKit supports both standard OAuth and Ruby server response formats. Configure the appropriate endpoints in `AuthConfig`:

- `.default` for standard OAuth servers
- `.rubyServer` for Ruby-based authentication servers

The library automatically handles response format detection and fallbacks.