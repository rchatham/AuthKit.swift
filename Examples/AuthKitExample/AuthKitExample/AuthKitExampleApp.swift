//
//  AuthKitExampleApp.swift
//  AuthKitExample
//
//  Created by Reid Chatham on 5/26/25.
//

import SwiftUI
import AuthKit

@main
struct AuthKitExampleApp: App {
    init() {
        // Handle UI testing launch arguments
        if ProcessInfo.processInfo.arguments.contains("--uitesting") {
            print("🧪 Running in UI testing mode")
        }
        
        if ProcessInfo.processInfo.arguments.contains("--reset-auth-state") {
            print("🔄 Resetting auth state for testing")
            // Clear any stored tokens
            Task {
                try? await KeychainTokenStorage().delete()
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
