import Fluent
import Vapor

struct SeedUsers: AsyncMigration {
    func prepare(on database: Database) async throws {
        // Only seed in development
        guard Environment.get("VAPOR_ENV") != "production" else {
            return
        }
        
        // Create test users
        let users = [
            User(
                email: "user@example.com",
                name: "Test User",
                passwordHash: try Bcrypt.hash("password123"),
                isAdmin: false,
                isEmailVerified: true
            ),
            User(
                email: "admin@example.com",
                name: "Admin User",
                passwordHash: try Bcrypt.hash("password123"),
                isAdmin: true,
                isEmailVerified: true
            )
        ]
        
        for user in users {
            try await user.save(on: database)
        }
    }
    
    func revert(on database: Database) async throws {
        try await User.query(on: database)
            .filter(\.$email ~~ ["user@example.com", "admin@example.com"])
            .delete()
    }
}