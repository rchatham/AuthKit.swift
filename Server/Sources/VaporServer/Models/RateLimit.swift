import Fluent
import Vapor

final class RateLimit: Model, Content {
    static let schema = "rate_limits"
    
    @ID(key: .id)
    var id: UUID?
    
    @Field(key: "identifier")
    var identifier: String
    
    @Field(key: "endpoint")
    var endpoint: String
    
    @Field(key: "attempts")
    var attempts: Int
    
    @Field(key: "window_start")
    var windowStart: Date
    
    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?
    
    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?
    
    init() { }
    
    init(
        id: UUID? = nil,
        identifier: String,
        endpoint: String,
        attempts: Int = 1,
        windowStart: Date = Date()
    ) {
        self.id = id
        self.identifier = identifier
        self.endpoint = endpoint
        self.attempts = attempts
        self.windowStart = windowStart
    }
}

// MARK: - Helper Methods

extension RateLimit {
    static func check(
        _ db: Database,
        identifier: String,
        endpoint: String,
        maxAttempts: Int,
        windowSeconds: TimeInterval
    ) async throws -> Bool {
        let windowStart = Date().addingTimeInterval(-windowSeconds)
        
        // Find existing rate limit entry
        let existing = try await RateLimit.query(on: db)
            .filter(\.$identifier == identifier)
            .filter(\.$endpoint == endpoint)
            .filter(\.$windowStart > windowStart)
            .first()
        
        if let existing = existing {
            // Check if limit exceeded
            if existing.attempts >= maxAttempts {
                return false
            }
            
            // Increment attempts
            existing.attempts += 1
            try await existing.save(on: db)
            return true
        } else {
            // Create new rate limit entry
            let rateLimit = RateLimit(
                identifier: identifier,
                endpoint: endpoint,
                attempts: 1,
                windowStart: Date()
            )
            try await rateLimit.save(on: db)
            return true
        }
    }
    
    static func cleanup(_ db: Database, olderThan date: Date) async throws {
        try await RateLimit.query(on: db)
            .filter(\.$windowStart < date)
            .delete()
    }
}