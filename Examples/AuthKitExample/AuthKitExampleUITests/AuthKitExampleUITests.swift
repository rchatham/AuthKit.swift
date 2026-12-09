//
//  AuthKitExampleUITests.swift
//  AuthKitExampleUITests
//
//  Created by Reid Chatham on 5/26/25.
//

import XCTest

final class AuthKitExampleUITests: XCTestCase {
    
    var app: XCUIApplication!
    
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        
        // Reset app state before each test
        app.launchArguments = ["--uitesting", "--reset-auth-state"]
        app.launch()
        
        // Wait for app to fully load
        _ = app.staticTexts["AuthKit Example"].waitForExistence(timeout: 5)
    }
    
    override func tearDownWithError() throws {
        app.terminate()
    }
    
    // MARK: - Basic UI Tests
    
    @MainActor
    func testAppLaunchesSuccessfully() throws {
        // Verify landing page elements exist
        XCTAssertTrue(app.staticTexts["AuthKit Example"].exists)
        XCTAssertTrue(app.staticTexts["Secure authentication made simple"].exists)
        XCTAssertTrue(app.buttons["Login"].exists)
        XCTAssertTrue(app.buttons["Sign Up"].exists)
        
        // Verify feature highlights
        XCTAssertTrue(app.staticTexts["Secure Login & Registration"].exists)
        XCTAssertTrue(app.staticTexts["Protected Content"].exists)
        XCTAssertTrue(app.staticTexts["Profile Management"].exists)
        XCTAssertTrue(app.staticTexts["Configurable Settings"].exists)
    }
    
    // MARK: - Login Flow Tests
    
    @MainActor
    func testLoginButtonOpensAuthModal() throws {
        let loginButton = app.buttons["Login"]
        XCTAssertTrue(loginButton.exists)
        
        loginButton.tap()
        
        // Wait for auth modal to appear
        let authModal = app.otherElements.containing(.staticText, identifier: "AuthKit Example").firstMatch
        XCTAssertTrue(authModal.waitForExistence(timeout: 3))
        
        // Verify auth form elements exist
        XCTAssertTrue(app.textFields.firstMatch.exists) // Email field
        XCTAssertTrue(app.secureTextFields.firstMatch.exists) // Password field
    }
    
    @MainActor
    func testSignUpButtonOpensAuthModal() throws {
        let signUpButton = app.buttons["Sign Up"]
        XCTAssertTrue(signUpButton.exists)
        
        signUpButton.tap()
        
        // Wait for auth modal to appear
        let authModal = app.otherElements.containing(.staticText, identifier: "AuthKit Example").firstMatch
        XCTAssertTrue(authModal.waitForExistence(timeout: 3))
        
        // Should start in register mode
        XCTAssertTrue(app.textFields.firstMatch.exists) // Email field
        XCTAssertTrue(app.secureTextFields.firstMatch.exists) // Password field
    }
    
    // MARK: - Authentication Flow Tests
    
    @MainActor
    func testLoginFlowWithValidCredentials() throws {
        // This test requires a mock server or test credentials
        // Start login flow
        app.buttons["Login"].tap()
        
        // Wait for auth modal
        let authModal = app.otherElements.containing(.staticText, identifier: "AuthKit Example").firstMatch
        XCTAssertTrue(authModal.waitForExistence(timeout: 3))
        
        // Fill in test credentials
        let emailField = app.textFields.firstMatch
        let passwordField = app.secureTextFields.firstMatch
        
        XCTAssertTrue(emailField.exists)
        XCTAssertTrue(passwordField.exists)
        
        emailField.tap()
        emailField.typeText("test@example.com")
        
        passwordField.tap()
        passwordField.typeText("password123")
        
        // Find and tap login/submit button
        let submitButton = app.buttons.matching(identifier: "Login").element
        if !submitButton.exists {
            // Try alternative button labels
            let altButton = app.buttons.containing(.staticText, identifier: "Log In").firstMatch
            if altButton.exists {
                altButton.tap()
            } else {
                // Look for any button that might be the submit button
                let possibleSubmitButton = app.buttons.element(boundBy: 0)
                possibleSubmitButton.tap()
            }
        } else {
            submitButton.tap()
        }
        
        // Wait and check what happens next
        sleep(2) // Give time for auth to process
        
        // Debug: Print all visible elements
        debugPrintVisibleElements()
        
        // Check if we're still on login page or if we've navigated somewhere
        let stillOnLandingPage = app.staticTexts["AuthKit Example"].exists && app.buttons["Login"].exists
        let onDashboard = app.staticTexts["Welcome!"].exists || app.staticTexts["Dashboard"].exists
        let onCustomDashboard = app.staticTexts["Custom Dashboard"].exists
        
        print("🔍 Login flow results:")
        print("  - Still on landing page: \(stillOnLandingPage)")
        print("  - On dashboard: \(onDashboard)")
        print("  - On custom dashboard: \(onCustomDashboard)")
        
        // This is the key assertion - after login, we should NOT be back on landing page
        XCTAssertFalse(stillOnLandingPage, "User should not be back on landing page after successful login")
        
        // We should be on some kind of dashboard
        let navigatedToAuthenticatedState = onDashboard || onCustomDashboard
        XCTAssertTrue(navigatedToAuthenticatedState, "User should be on dashboard after successful login")
    }
    
    @MainActor
    func testLoginFlowBehaviorConfiguration() throws {
        // Test different post-login behaviors
        
        // First, open settings to configure behavior
        let settingsButton = app.buttons.matching(NSPredicate(format: "identifier CONTAINS 'gear'")).firstMatch
        if settingsButton.exists {
            settingsButton.tap()
            
            // Configure different behaviors and test each one
            // This would require implementing the settings UI tests
        }
    }
    
    // MARK: - State Management Tests
    
    @MainActor
    func testAuthStateManagement() throws {
        // Test that auth state changes are properly reflected in UI
        
        // Start unauthenticated
        XCTAssertTrue(app.buttons["Login"].exists)
        XCTAssertTrue(app.buttons["Sign Up"].exists)
        
        // Attempt login (this will help us see what happens)
        app.buttons["Login"].tap()
        
        // Wait for modal
        _ = app.otherElements.containing(.staticText, identifier: "AuthKit Example").firstMatch.waitForExistence(timeout: 3)
        
        // Check the current auth state through UI elements
        let authStateIndicators = [
            "Welcome!",
            "Dashboard", 
            "Custom Dashboard",
            "You are successfully authenticated",
            "Logout"
        ]
        
        var foundAuthenticatedState = false
        for indicator in authStateIndicators {
            if app.staticTexts[indicator].exists {
                foundAuthenticatedState = true
                print("🎯 Found authenticated state indicator: \(indicator)")
                break
            }
        }
        
        print("🔍 Auth state check: authenticated = \(foundAuthenticatedState)")
    }
    
    // MARK: - Configuration Tests
    
    @MainActor
    func testConfigurationAccess() throws {
        // Test that configuration screen is accessible
        let gearButton = app.buttons.matching(NSPredicate(format: "identifier CONTAINS 'gear'")).firstMatch
        
        if gearButton.exists {
            gearButton.tap()
            
            // Should open configuration view
            // Add assertions for configuration elements when they exist
            sleep(1)
            debugPrintVisibleElements()
        } else {
            print("⚠️ No gear/settings button found")
        }
    }
    
    // MARK: - Debug Helpers
    
    private func debugPrintVisibleElements() {
        print("🔍 DEBUG: Current visible elements:")
        print("Static Texts:")
        for i in 0..<min(app.staticTexts.count, 10) {
            let element = app.staticTexts.element(boundBy: i)
            if element.exists {
                print("  - \(element.label)")
            }
        }
        
        print("Buttons:")
        for i in 0..<min(app.buttons.count, 10) {
            let element = app.buttons.element(boundBy: i)
            if element.exists {
                print("  - \(element.label) (identifier: \(element.identifier))")
            }
        }
        
        print("Text Fields:")
        for i in 0..<app.textFields.count {
            let element = app.textFields.element(boundBy: i)
            if element.exists {
                print("  - \(element.placeholderValue ?? "no placeholder") (identifier: \(element.identifier))")
            }
        }
    }
    
    @MainActor
    func testLoginFlowDetailed() throws {
        print("🚀 Starting detailed login flow test")
        
        // Step 1: Verify initial state
        print("📍 Step 1: Verifying initial state")
        XCTAssertTrue(app.staticTexts["AuthKit Example"].exists)
        XCTAssertTrue(app.buttons["Login"].exists)
        debugPrintVisibleElements()
        
        // Step 2: Tap login button
        print("📍 Step 2: Tapping login button")
        app.buttons["Login"].tap()
        sleep(1)
        debugPrintVisibleElements()
        
        // Step 3: Check if modal appeared
        print("📍 Step 3: Checking for auth modal")
        let modalExists = app.otherElements.containing(.staticText, identifier: "AuthKit Example").firstMatch.waitForExistence(timeout: 5)
        print("Modal exists: \(modalExists)")
        
        if modalExists {
            // Step 4: Try to fill credentials and submit
            print("📍 Step 4: Attempting to fill credentials")
            
            let emailField = app.textFields.firstMatch
            let passwordField = app.secureTextFields.firstMatch
            
            if emailField.exists && passwordField.exists {
                emailField.tap()
                emailField.typeText("test@example.com")
                
                passwordField.tap() 
                passwordField.typeText("password123")
                
                print("📍 Step 5: Looking for submit button")
                debugPrintVisibleElements()
                
                // Try to find and tap submit button
                let submitButtons = [
                    app.buttons["Login"],
                    app.buttons["Log In"],
                    app.buttons["Sign In"],
                    app.buttons.matching(NSPredicate(format: "label CONTAINS 'Login'")).firstMatch,
                    app.buttons.element(boundBy: 0) // Last resort
                ]
                
                var submitButtonFound = false
                for button in submitButtons {
                    if button.exists {
                        print("📍 Found submit button: \(button.label)")
                        button.tap()
                        submitButtonFound = true
                        break
                    }
                }
                
                if submitButtonFound {
                    print("📍 Step 6: Waiting for auth response")
                    sleep(3) // Wait for auth processing
                    
                    print("📍 Step 7: Checking final state")
                    debugPrintVisibleElements()
                    
                    // Check what screen we're on
                    let backOnLanding = app.staticTexts["AuthKit Example"].exists && app.staticTexts["Secure authentication made simple"].exists
                    let onDashboard = app.staticTexts["Welcome!"].exists
                    let onCustomDashboard = app.staticTexts["Custom Dashboard"].exists
                    
                    print("🎯 Final state:")
                    print("  - Back on landing: \(backOnLanding)")
                    print("  - On dashboard: \(onDashboard)")  
                    print("  - On custom dashboard: \(onCustomDashboard)")
                    
                    // The issue: if backOnLanding is true, that's the bug!
                    if backOnLanding {
                        XCTFail("❌ BUG CONFIRMED: User is back on landing page after login attempt!")
                    }
                } else {
                    XCTFail("Could not find submit button")
                }
            } else {
                XCTFail("Could not find email/password fields")
            }
        } else {
            XCTFail("Auth modal did not appear")
        }
    }
    
    @MainActor
    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
}