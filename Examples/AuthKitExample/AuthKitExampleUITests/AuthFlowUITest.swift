import XCTest

final class AuthFlowUITest: XCTestCase {
    
    var app: XCUIApplication!
    
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--mock-auth"]
        app.launch()
    }
    
    func testMockAuthFlow() throws {
        // Initial state - should see "Mock Auth Test" and "Unauthenticated"
        XCTAssertTrue(app.staticTexts["Mock Auth Test"].exists)
        XCTAssertTrue(app.staticTexts["Unauthenticated"].exists)
        XCTAssertTrue(app.buttons["Login"].exists)
        
        // Tap login button
        app.buttons["Login"].tap()
        
        // Should see auth modal
        sleep(1)
        
        // Enter test credentials
        let emailField = app.textFields.firstMatch
        if emailField.exists {
            emailField.tap()
            emailField.typeText("test@example.com")
        }
        
        let passwordField = app.secureTextFields.firstMatch  
        if passwordField.exists {
            passwordField.tap()
            passwordField.typeText("password123")
        }
        
        // Find and tap the login button in the modal
        let loginButtons = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'log'"))
        if loginButtons.count > 0 {
            loginButtons.element(boundBy: 0).tap()
        }
        
        // Wait for authentication and modal dismissal
        sleep(4)
        
        // Should now see authenticated state
        XCTAssertTrue(app.staticTexts["Authenticated"].exists || app.staticTexts["You are logged in!"].exists,
                     "Should show authenticated state after login")
        XCTAssertFalse(app.staticTexts["Unauthenticated"].exists,
                      "Should not show unauthenticated state after login")
    }
}