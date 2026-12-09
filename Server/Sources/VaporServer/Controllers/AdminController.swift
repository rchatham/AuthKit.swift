import Vapor
import Fluent

struct AdminController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let admin = routes.grouped("admin")
            .grouped(JWTBearerAuthenticator())
            .grouped(User.guardMiddleware())
            .grouped(AdminMiddleware())
        
        // User management
        admin.get("users", use: listUsers)
        admin.get("users", ":userID", use: getUser)
        admin.patch("users", ":userID", use: updateUser)
        admin.delete("users", ":userID", use: deleteUser)
        admin.post("users", ":userID", "unlock", use: unlockUser)
        admin.post("users", ":userID", "verify-email", use: verifyUserEmail)
        
        // System stats
        admin.get("stats", use: getStats)
    }
    
    // MARK: - User Management
    
    func listUsers(req: Request) async throws -> Page<User.Public> {
        let page = try await User.query(on: req.db)
            .sort(\.$createdAt, .descending)
            .paginate(for: req)
        
        return page.map { $0.asPublic() }
    }
    
    func getUser(req: Request) async throws -> User.Public {
        guard let userID = req.parameters.get("userID", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid user ID")
        }
        
        guard let user = try await User.find(userID, on: req.db) else {
            throw Abort(.notFound, reason: "User not found")
        }
        
        return user.asPublic()
    }
    
    func updateUser(req: Request) async throws -> User.Public {
        guard let userID = req.parameters.get("userID", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid user ID")
        }
        
        struct UpdateUserRequest: Content, Validatable {
            let name: String?
            let email: String?
            let isAdmin: Bool?
            let isEmailVerified: Bool?
            
            static func validations(_ validations: inout Validations) {
                validations.add("email", as: String?.self, is: .nil || .email, required: false)
                validations.add("name", as: String?.self, is: .nil || !.empty, required: false)
            }
        }
        
        try UpdateUserRequest.validate(content: req)
        let updateReq = try req.content.decode(UpdateUserRequest.self)
        
        guard let user = try await User.find(userID, on: req.db) else {
            throw Abort(.notFound, reason: "User not found")
        }
        
        // Prevent admin from removing their own admin status
        let currentUser = try req.auth.require(User.self)
        if user.id == currentUser.id && updateReq.isAdmin == false {
            throw Abort(.badRequest, reason: "Cannot remove your own admin status")
        }
        
        // Update fields if provided
        if let name = updateReq.name {
            user.name = name
        }
        
        if let email = updateReq.email {
            // Check if email is already taken
            let existingUser = try await User.query(on: req.db)
                .filter(\.$email == email.lowercased())
                .filter(\.$id != userID)
                .first()
            
            if existingUser != nil {
                throw Abort(.conflict, reason: "Email already in use")
            }
            
            user.email = email.lowercased()
        }
        
        if let isAdmin = updateReq.isAdmin {
            user.isAdmin = isAdmin
        }
        
        if let isEmailVerified = updateReq.isEmailVerified {
            user.isEmailVerified = isEmailVerified
            if isEmailVerified {
                user.emailVerificationToken = nil
                user.emailVerificationExpiresAt = nil
            }
        }
        
        try await user.save(on: req.db)
        return user.asPublic()
    }
    
    func deleteUser(req: Request) async throws -> MessageResponse {
        guard let userID = req.parameters.get("userID", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid user ID")
        }
        
        guard let user = try await User.find(userID, on: req.db) else {
            throw Abort(.notFound, reason: "User not found")
        }
        
        // Prevent admin from deleting themselves
        let currentUser = try req.auth.require(User.self)
        if user.id == currentUser.id {
            throw Abort(.badRequest, reason: "Cannot delete your own account")
        }
        
        try await user.delete(on: req.db)
        return MessageResponse(message: "User deleted successfully")
    }
    
    func unlockUser(req: Request) async throws -> User.Public {
        guard let userID = req.parameters.get("userID", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid user ID")
        }
        
        guard let user = try await User.find(userID, on: req.db) else {
            throw Abort(.notFound, reason: "User not found")
        }
        
        user.resetFailedAttempts()
        try await user.save(on: req.db)
        
        return user.asPublic()
    }
    
    func verifyUserEmail(req: Request) async throws -> User.Public {
        guard let userID = req.parameters.get("userID", as: UUID.self) else {
            throw Abort(.badRequest, reason: "Invalid user ID")
        }
        
        guard let user = try await User.find(userID, on: req.db) else {
            throw Abort(.notFound, reason: "User not found")
        }
        
        user.verifyEmail()
        try await user.save(on: req.db)
        
        return user.asPublic()
    }
    
    // MARK: - System Stats
    
    func getStats(req: Request) async throws -> SystemStats {
        let totalUsers = try await User.query(on: req.db).count()
        let verifiedUsers = try await User.query(on: req.db)
            .filter(\.$isEmailVerified == true)
            .count()
        let lockedUsers = try await User.query(on: req.db)
            .filter(\.$lockedUntil > Date())
            .count()
        let adminUsers = try await User.query(on: req.db)
            .filter(\.$isAdmin == true)
            .count()
        
        let recentSignups = try await User.query(on: req.db)
            .filter(\.$createdAt > Date().addingTimeInterval(-24 * 60 * 60))
            .count()
        
        let activeRefreshTokens = try await RefreshToken.query(on: req.db)
            .filter(\.$expiresAt > Date())
            .filter(\.$revokedAt == nil)
            .count()
        
        return SystemStats(
            totalUsers: totalUsers,
            verifiedUsers: verifiedUsers,
            lockedUsers: lockedUsers,
            adminUsers: adminUsers,
            recentSignups: recentSignups,
            activeRefreshTokens: activeRefreshTokens
        )
    }
}

// MARK: - Response Models

struct SystemStats: Content {
    let totalUsers: Int
    let verifiedUsers: Int
    let lockedUsers: Int
    let adminUsers: Int
    let recentSignups: Int
    let activeRefreshTokens: Int
}