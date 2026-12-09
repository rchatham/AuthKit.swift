import Fluent
import SQLKit

struct CreateRefreshTokens: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("refresh_tokens")
            .id()
            .field("token", .string, .required)
            .field("user_id", .uuid, .required, .references("users", "id", onDelete: .cascade))
            .field("expires_at", .datetime, .required)
            .field("revoked_at", .datetime)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .unique(on: "token")
            .create()
        
        // Create index on token for fast lookups
        if database is SQLDatabase {
            try await (database as! SQLDatabase).raw("""
                CREATE INDEX IF NOT EXISTS idx_refresh_tokens_token ON refresh_tokens(token)
                """).run()
        }
    }
    
    func revert(on database: Database) async throws {
        try await database.schema("refresh_tokens").delete()
    }
}