import Fluent
import SQLKit

struct CreateRateLimits: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema("rate_limits")
            .id()
            .field("identifier", .string, .required)
            .field("endpoint", .string, .required)
            .field("attempts", .int, .required)
            .field("window_start", .datetime, .required)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .create()
        
        // Create composite index for efficient queries
        if database is SQLDatabase {
            try await (database as! SQLDatabase).raw("""
                CREATE INDEX IF NOT EXISTS idx_rate_limits_composite 
                ON rate_limits(identifier, endpoint, window_start)
                """).run()
        }
    }
    
    func revert(on database: Database) async throws {
        try await database.schema("rate_limits").delete()
    }
}