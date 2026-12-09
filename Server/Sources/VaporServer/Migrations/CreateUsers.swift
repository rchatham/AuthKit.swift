import Fluent
import SQLKit

struct CreateUsers: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("users")
            .id()
            .field("email", .string, .required)
            .field("name", .string, .required)
            .field("password_hash", .string, .required)
            .field("is_admin", .bool, .required, .sql(.default(false)))
            .field("is_email_verified", .bool, .required, .sql(.default(false)))
            .field("email_verification_token", .string)
            .field("email_verification_expires_at", .datetime)
            .field("password_reset_token", .string)
            .field("password_reset_expires_at", .datetime)
            .field("failed_login_attempts", .int, .required, .sql(.default(0)))
            .field("locked_until", .datetime)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .unique(on: "email")
            .create()
        
        // Create indexes for performance
        if database is SQLDatabase {
            // For SQL databases, create proper indexes
            try await (database as! SQLDatabase).raw("""
                CREATE INDEX IF NOT EXISTS idx_users_email_verification_token ON users(email_verification_token)
                """).run()
            
            try await (database as! SQLDatabase).raw("""
                CREATE INDEX IF NOT EXISTS idx_users_password_reset_token ON users(password_reset_token)
                """).run()
        }
    }
    
    func revert(on database: Database) async throws {
        try await database.schema("users").delete()
    }
}