import Fluent
import Vapor

struct SeedAdminUser: AsyncMigration {
    func prepare(on database: Database) async throws {
        // Only seed in development environment
        guard Environment.get("VAPOR_ENV") != "production" else {
            return
        }
        
        // No need to create a new app instance here
        
        // Create test users with hashed passwords
        let users = [
            User(
                email: "admin@example.com",
                name: "Admin User",
                passwordHash: try Bcrypt.hash("admin123"),
                isAdmin: true,
                isEmailVerified: true
            ),
            User(
                email: "user@example.com",
                name: "Test User",
                passwordHash: try Bcrypt.hash("password123"),
                isAdmin: false,
                isEmailVerified: true
            )
        ]
        
        for user in users {
            try await user.save(on: database)
        }
    }
    
    func revert(on database: Database) async throws {
        try await User.query(on: database)
            .group(.or) { or in
                or.filter(\.$email == "admin@example.com")
                or.filter(\.$email == "user@example.com")
            }
            .delete()
    }
}