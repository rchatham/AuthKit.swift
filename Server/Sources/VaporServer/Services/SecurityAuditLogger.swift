import Vapor

/// Service for logging security-related events for audit purposes
struct SecurityAuditLogger {
    let logger: Logger

    init(logger: Logger) {
        self.logger = logger
    }

    // MARK: - Authentication Events

    /// Log a successful login attempt
    func logLoginSuccess(userId: UUID, email: String, ip: String, requestId: String) {
        logger.notice("🔓 [AUDIT] [\(requestId)] LOGIN_SUCCESS user=\(userId) email=\(email) ip=\(ip)")
    }

    /// Log a failed login attempt
    func logLoginFailure(email: String, reason: LoginFailureReason, ip: String, requestId: String) {
        logger.warning("🔒 [AUDIT] [\(requestId)] LOGIN_FAILURE email=\(email) reason=\(reason.rawValue) ip=\(ip)")
    }

    /// Log user registration
    func logRegistration(userId: UUID, email: String, ip: String, requestId: String) {
        logger.notice("👤 [AUDIT] [\(requestId)] REGISTRATION user=\(userId) email=\(email) ip=\(ip)")
    }

    /// Log logout
    func logLogout(userId: UUID, email: String, requestId: String) {
        logger.info("🚪 [AUDIT] [\(requestId)] LOGOUT user=\(userId) email=\(email)")
    }

    // MARK: - Account Security Events

    /// Log account lockout
    func logAccountLockout(userId: UUID, email: String, failedAttempts: Int, lockoutDuration: TimeInterval, ip: String, requestId: String) {
        let durationMinutes = Int(lockoutDuration / 60)
        logger.warning("🔐 [AUDIT] [\(requestId)] ACCOUNT_LOCKED user=\(userId) email=\(email) failed_attempts=\(failedAttempts) lockout_minutes=\(durationMinutes) ip=\(ip)")
    }

    /// Log account unlock (manual or automatic)
    func logAccountUnlock(userId: UUID, email: String, unlockedBy: UnlockMethod, requestId: String) {
        logger.notice("🔓 [AUDIT] [\(requestId)] ACCOUNT_UNLOCKED user=\(userId) email=\(email) method=\(unlockedBy.rawValue)")
    }

    /// Log email verification
    func logEmailVerified(userId: UUID, email: String, requestId: String) {
        logger.notice("✉️ [AUDIT] [\(requestId)] EMAIL_VERIFIED user=\(userId) email=\(email)")
    }

    /// Log password change
    func logPasswordChange(userId: UUID, email: String, requestId: String) {
        logger.notice("🔑 [AUDIT] [\(requestId)] PASSWORD_CHANGED user=\(userId) email=\(email)")
    }

    /// Log password reset request
    func logPasswordResetRequest(email: String, ip: String, requestId: String) {
        logger.info("📧 [AUDIT] [\(requestId)] PASSWORD_RESET_REQUESTED email=\(email) ip=\(ip)")
    }

    /// Log password reset completion
    func logPasswordResetComplete(userId: UUID, email: String, requestId: String) {
        logger.notice("🔑 [AUDIT] [\(requestId)] PASSWORD_RESET_COMPLETE user=\(userId) email=\(email)")
    }

    // MARK: - Token Events

    /// Log token refresh
    func logTokenRefresh(userId: UUID, email: String, requestId: String) {
        logger.info("🔄 [AUDIT] [\(requestId)] TOKEN_REFRESH user=\(userId) email=\(email)")
    }

    /// Log token revocation
    func logTokenRevoked(userId: UUID, email: String, reason: TokenRevocationReason, requestId: String) {
        logger.notice("❌ [AUDIT] [\(requestId)] TOKEN_REVOKED user=\(userId) email=\(email) reason=\(reason.rawValue)")
    }

    // MARK: - Admin Events

    /// Log admin action
    func logAdminAction(adminId: UUID, adminEmail: String, action: AdminAction, targetUserId: UUID?, requestId: String) {
        let targetInfo = targetUserId.map { "target_user=\($0)" } ?? ""
        logger.warning("👮 [AUDIT] [\(requestId)] ADMIN_ACTION admin=\(adminId) admin_email=\(adminEmail) action=\(action.rawValue) \(targetInfo)")
    }

    // MARK: - Rate Limiting Events

    /// Log rate limit exceeded
    func logRateLimitExceeded(identifier: String, endpoint: String, ip: String, requestId: String) {
        logger.warning("⚠️ [AUDIT] [\(requestId)] RATE_LIMIT_EXCEEDED identifier=\(identifier) endpoint=\(endpoint) ip=\(ip)")
    }

    // MARK: - Suspicious Activity

    /// Log suspicious activity
    func logSuspiciousActivity(description: String, ip: String, userId: UUID? = nil, requestId: String) {
        let userInfo = userId.map { "user=\($0)" } ?? "user=anonymous"
        logger.error("🚨 [AUDIT] [\(requestId)] SUSPICIOUS_ACTIVITY \(userInfo) ip=\(ip) description=\"\(description)\"")
    }
}

// MARK: - Audit Event Types

enum LoginFailureReason: String {
    case invalidCredentials = "invalid_credentials"
    case accountLocked = "account_locked"
    case emailNotVerified = "email_not_verified"
    case userNotFound = "user_not_found"
}

enum UnlockMethod: String {
    case manual = "manual_admin"
    case automatic = "automatic_timeout"
}

enum TokenRevocationReason: String {
    case logout = "logout"
    case passwordChange = "password_change"
    case securityConcern = "security_concern"
    case adminAction = "admin_action"
}

enum AdminAction: String {
    case viewUsers = "view_users"
    case viewUser = "view_user"
    case updateUser = "update_user"
    case deleteUser = "delete_user"
    case unlockAccount = "unlock_account"
    case verifyEmail = "verify_email"
    case viewStats = "view_stats"
}

// MARK: - Application Extension

extension Application {
    struct SecurityAuditLoggerKey: StorageKey {
        typealias Value = SecurityAuditLogger
    }

    var securityAudit: SecurityAuditLogger {
        get {
            if let existing = storage[SecurityAuditLoggerKey.self] {
                return existing
            }
            let newLogger = SecurityAuditLogger(logger: logger)
            storage[SecurityAuditLoggerKey.self] = newLogger
            return newLogger
        }
        set {
            storage[SecurityAuditLoggerKey.self] = newValue
        }
    }
}

extension Request {
    var securityAudit: SecurityAuditLogger {
        application.securityAudit
    }

    /// Get client IP address, checking X-Forwarded-For and X-Real-IP headers
    var clientIP: String {
        headers.first(name: "X-Forwarded-For")?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces)
            ?? headers.first(name: "X-Real-IP")
            ?? remoteAddress?.ipAddress
            ?? "unknown"
    }
}
