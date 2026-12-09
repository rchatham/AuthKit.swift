import Vapor
import Fluent

struct AuthController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        // Public auth routes with rate limiting
        let auth = routes.grouped("auth")
        let rateLimitedAuth = auth.grouped(RateLimitMiddleware(maxAttempts: 5, windowSeconds: 60, endpoint: "auth"))
        
        rateLimitedAuth.post("register", use: register)
        rateLimitedAuth.post("login", use: login)
        auth.post("refresh", use: refreshToken)
        auth.get("verify-email", ":token", use: verifyEmail)
        rateLimitedAuth.post("forgot-password", use: forgotPassword)
        rateLimitedAuth.post("reset-password", use: resetPassword)
        
        // Legacy Ruby server compatible endpoints
        routes.post("login", use: login)
        routes.get("verify", use: validateToken)
        
        // Protected routes
        let protected = routes.grouped(JWTBearerAuthenticator())
            .grouped(User.guardMiddleware())
        
        protected.get("profile", use: getProfile)
        protected.post("logout", use: logout)
        protected.post("change-password", use: changePassword)
    }
    
    // MARK: - Registration
    
    func register(req: Request) async throws -> LoginResponse {
        try RegisterRequest.validate(content: req)
        let registerReq = try req.content.decode(RegisterRequest.self)
        
        // Check if email already exists
        let existingUser = try await User.query(on: req.db)
            .filter(\.$email == registerReq.email.lowercased())
            .first()
        
        if existingUser != nil {
            throw Abort(.conflict, reason: "Email already registered")
        }
        
        // Create new user
        let passwordHash = try Bcrypt.hash(registerReq.password)
        let user = User(
            email: registerReq.email.lowercased(),
            name: registerReq.name,
            passwordHash: passwordHash
        )
        
        // Generate email verification token
        user.generateEmailVerificationToken()
        
        try await user.save(on: req.db)

        // Log registration
        req.securityAudit.logRegistration(
            userId: user.id!,
            email: user.email,
            ip: req.clientIP,
            requestId: req.requestId
        )

        // Queue verification email for background delivery
        if req.application.emailService != nil, let verificationToken = user.emailVerificationToken {
            await req.emailQueue.enqueue(
                EmailQueue.EmailJob(
                    id: UUID(),
                    type: .verification(token: verificationToken),
                    user: user.emailData,
                    timestamp: Date()
                )
            )
        }

        // Generate tokens
        let accessToken = try await req.application.jwtService.generateAccessToken(for: user)
        let refreshToken = try RefreshToken.generate(for: user)
        try await refreshToken.save(on: req.db)

        return LoginResponse(
            token: accessToken,
            user_id: user.id!,
            refresh_token: refreshToken.token
        )
    }

    // MARK: - Login

    func login(req: Request) async throws -> LoginResponse {
        try LoginRequest.validate(content: req)
        let loginReq = try req.content.decode(LoginRequest.self)

        // Find user by email
        guard let user = try await User.query(on: req.db)
            .filter(\.$email == loginReq.username.lowercased())
            .first() else {
            req.securityAudit.logLoginFailure(
                email: loginReq.username,
                reason: .userNotFound,
                ip: req.clientIP,
                requestId: req.requestId
            )
            throw Abort(.unauthorized, reason: "Invalid credentials")
        }

        // Check if account is locked
        if user.isLocked() {
            req.securityAudit.logLoginFailure(
                email: user.email,
                reason: .accountLocked,
                ip: req.clientIP,
                requestId: req.requestId
            )
            var headers = HTTPHeaders()
            headers.add(name: "X-Lock-Time", value: user.lockedUntil?.ISO8601Format() ?? "")
            throw Abort(.unauthorized, headers: headers, reason: "Account locked due to too many failed attempts")
        }

        // Verify password
        let passwordValid = try Bcrypt.verify(loginReq.password, created: user.passwordHash)

        if !passwordValid {
            let wasLocked = user.isLocked()
            user.incrementFailedAttempts()
            try await user.save(on: req.db)

            req.securityAudit.logLoginFailure(
                email: user.email,
                reason: .invalidCredentials,
                ip: req.clientIP,
                requestId: req.requestId
            )

            // Check if account just got locked
            if !wasLocked && user.isLocked() {
                req.securityAudit.logAccountLockout(
                    userId: user.id!,
                    email: user.email,
                    failedAttempts: user.failedLoginAttempts,
                    lockoutDuration: User.serverConfig.lockout.lockoutDuration,
                    ip: req.clientIP,
                    requestId: req.requestId
                )
            }

            throw Abort(.unauthorized, reason: "Invalid credentials")
        }

        // Reset failed attempts on successful login
        user.resetFailedAttempts()
        try await user.save(on: req.db)

        // Log successful login
        req.securityAudit.logLoginSuccess(
            userId: user.id!,
            email: user.email,
            ip: req.clientIP,
            requestId: req.requestId
        )

        // Generate tokens
        let accessToken = try await req.application.jwtService.generateAccessToken(for: user)
        let refreshToken = try RefreshToken.generate(for: user)
        try await refreshToken.save(on: req.db)

        return LoginResponse(
            token: accessToken,
            user_id: user.id!,
            refresh_token: refreshToken.token
        )
    }
    
    // MARK: - Token Refresh

    func refreshToken(req: Request) async throws -> TokenResponse {
        let refreshReq = try req.content.decode(RefreshTokenRequest.self)

        // Find refresh token
        guard let refreshToken = try await RefreshToken.query(on: req.db)
            .filter(\.$token == refreshReq.refreshToken)
            .with(\.$user)
            .first() else {
            throw Abort(.unauthorized, reason: "Invalid refresh token")
        }

        // Validate refresh token
        guard refreshToken.isValid else {
            throw Abort(.unauthorized, reason: "Refresh token expired or revoked")
        }

        let user = refreshToken.user

        // Log token refresh
        req.securityAudit.logTokenRefresh(
            userId: user.id!,
            email: user.email,
            requestId: req.requestId
        )

        // Generate new access token
        let accessToken = try await req.application.jwtService.generateAccessToken(for: user)

        // Optionally rotate refresh token
        if Environment.get("ROTATE_REFRESH_TOKENS") == "true" {
            refreshToken.revoke()
            try await refreshToken.save(on: req.db)

            let newRefreshToken = try RefreshToken.generate(for: user)
            try await newRefreshToken.save(on: req.db)

            return TokenResponse(
                access_token: accessToken,
                refresh_token: newRefreshToken.token
            )
        }

        return TokenResponse(
            access_token: accessToken,
            refresh_token: refreshToken.token
        )
    }
    
    // MARK: - Token Validation (Ruby Server Compatible)
    
    func validateToken(req: Request) async throws -> ValidationResponse {
        guard let bearerAuth = req.headers.bearerAuthorization else {
            return ValidationResponse(valid: false, user_id: nil)
        }
        
        do {
            let payload = try await req.application.jwtService.verify(bearerAuth.token)
            
            // Verify user still exists and is not locked
            guard let user = try await User.find(payload.userID, on: req.db),
                  !user.isLocked() else {
                return ValidationResponse(valid: false, user_id: nil)
            }
            
            return ValidationResponse(valid: true, user_id: user.id)
        } catch {
            return ValidationResponse(valid: false, user_id: nil)
        }
    }
    
    // MARK: - Email Verification

    func verifyEmail(req: Request) async throws -> MessageResponse {
        guard let token = req.parameters.get("token") else {
            throw Abort(.badRequest, reason: "Missing verification token")
        }

        // Find user with this token
        guard let user = try await User.query(on: req.db)
            .filter(\.$emailVerificationToken == token)
            .first() else {
            throw Abort(.notFound, reason: "Invalid verification token")
        }

        // Check if token is expired
        if let expiresAt = user.emailVerificationExpiresAt,
           expiresAt < Date() {
            throw Abort(.gone, reason: "Verification token expired")
        }

        // Verify email
        user.verifyEmail()
        try await user.save(on: req.db)

        // Log email verification
        req.securityAudit.logEmailVerified(
            userId: user.id!,
            email: user.email,
            requestId: req.requestId
        )

        return MessageResponse(message: "Email verified successfully")
    }
    
    // MARK: - Password Reset

    func forgotPassword(req: Request) async throws -> MessageResponse {
        try PasswordResetRequest.validate(content: req)
        let resetReq = try req.content.decode(PasswordResetRequest.self)

        // Log password reset request (always, for security monitoring)
        req.securityAudit.logPasswordResetRequest(
            email: resetReq.email,
            ip: req.clientIP,
            requestId: req.requestId
        )

        // Find user by email
        guard let user = try await User.query(on: req.db)
            .filter(\.$email == resetReq.email.lowercased())
            .first() else {
            // Don't reveal if email exists
            return MessageResponse(message: "If your email is registered, you will receive a password reset link")
        }

        // Generate reset token
        user.generatePasswordResetToken()
        try await user.save(on: req.db)

        // Queue password reset email for background delivery
        if req.application.emailService != nil, let resetToken = user.passwordResetToken {
            await req.emailQueue.enqueue(
                EmailQueue.EmailJob(
                    id: UUID(),
                    type: .passwordReset(token: resetToken),
                    user: user.emailData,
                    timestamp: Date()
                )
            )
        }

        return MessageResponse(message: "If your email is registered, you will receive a password reset link")
    }

    func resetPassword(req: Request) async throws -> MessageResponse {
        try PasswordResetConfirmRequest.validate(content: req)
        let resetReq = try req.content.decode(PasswordResetConfirmRequest.self)

        // Find user with this reset token
        guard let user = try await User.query(on: req.db)
            .filter(\.$passwordResetToken == resetReq.token)
            .first() else {
            throw Abort(.notFound, reason: "Invalid reset token")
        }

        // Check if token is expired
        if let expiresAt = user.passwordResetExpiresAt,
           expiresAt < Date() {
            throw Abort(.gone, reason: "Reset token expired")
        }

        // Update password
        user.passwordHash = try Bcrypt.hash(resetReq.password)
        user.clearPasswordResetToken()
        user.resetFailedAttempts()
        try await user.save(on: req.db)

        // Revoke all refresh tokens for security
        try await RefreshToken.query(on: req.db)
            .filter(\.$user.$id == user.id!)
            .delete()

        // Log password reset completion
        req.securityAudit.logPasswordResetComplete(
            userId: user.id!,
            email: user.email,
            requestId: req.requestId
        )

        return MessageResponse(message: "Password reset successfully")
    }
    
    // MARK: - Protected Routes

    func getProfile(req: Request) async throws -> User.Public {
        let user = try req.auth.require(User.self)
        return user.asPublic()
    }

    func logout(req: Request) async throws -> MessageResponse {
        let user = try req.auth.require(User.self)

        // Blacklist current access token (if token blacklist is enabled)
        if let blacklist = req.tokenBlacklist,
           let bearerAuth = req.headers.bearerAuthorization {
            do {
                let payload = try await req.application.jwtService.verify(bearerAuth.token)
                try await blacklist.blacklist(token: bearerAuth.token, expiresAt: payload.expiration.value)
            } catch {
                req.logger.warning("[Logout] Failed to blacklist token: \(error)")
            }
        }

        // Revoke all refresh tokens
        try await req.db.transaction { db in
            for token in try await RefreshToken.query(on: db)
                .filter(\.$user.$id == user.id!)
                .all() {
                token.revoke()
                try await token.save(on: db)
            }
        }

        // Log logout
        req.securityAudit.logLogout(
            userId: user.id!,
            email: user.email,
            requestId: req.requestId
        )

        // Log token revocation
        req.securityAudit.logTokenRevoked(
            userId: user.id!,
            email: user.email,
            reason: .logout,
            requestId: req.requestId
        )

        return MessageResponse(message: "Logged out successfully")
    }

    func changePassword(req: Request) async throws -> MessageResponse {
        let user = try req.auth.require(User.self)

        struct ChangePasswordRequest: Content, Validatable {
            let currentPassword: String
            let newPassword: String

            static func validations(_ validations: inout Validations) {
                validations.add("currentPassword", as: String.self, is: !.empty)
                validations.add("newPassword", as: String.self, is: .count(8...))
            }
        }

        try ChangePasswordRequest.validate(content: req)
        let changeReq = try req.content.decode(ChangePasswordRequest.self)

        // Verify current password
        guard try Bcrypt.verify(changeReq.currentPassword, created: user.passwordHash) else {
            throw Abort(.unauthorized, reason: "Current password is incorrect")
        }

        // Update password
        user.passwordHash = try Bcrypt.hash(changeReq.newPassword)
        try await user.save(on: req.db)

        // Blacklist all user tokens (if token blacklist is enabled)
        // This immediately invalidates all access tokens
        if let blacklist = req.tokenBlacklist {
            do {
                // Blacklist all tokens for the max access token lifetime
                let blacklistUntil = Date().addingTimeInterval(User.serverConfig.accessTokenLifetime)
                try await blacklist.blacklistUserTokens(userId: user.id!, expiresAt: blacklistUntil)
            } catch {
                req.logger.warning("[ChangePassword] Failed to blacklist user tokens: \(error)")
            }
        }

        // Revoke all refresh tokens for security
        try await RefreshToken.query(on: req.db)
            .filter(\.$user.$id == user.id!)
            .delete()

        // Log password change
        req.securityAudit.logPasswordChange(
            userId: user.id!,
            email: user.email,
            requestId: req.requestId
        )

        // Log token revocation
        req.securityAudit.logTokenRevoked(
            userId: user.id!,
            email: user.email,
            reason: .passwordChange,
            requestId: req.requestId
        )

        return MessageResponse(message: "Password changed successfully")
    }
}