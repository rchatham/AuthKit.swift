import Vapor

// MARK: - Email Service Protocol

protocol EmailService {
    func sendVerificationEmail(to user: User, on req: Request) async throws
    func sendPasswordResetEmail(to user: User, on req: Request) async throws
}

// MARK: - Mock Email Service (for development)

struct MockEmailService: EmailService {
    let logger: Logger
    let baseURL: String

    init(logger: Logger, baseURL: String = "http://localhost:8080") {
        self.logger = logger
        self.baseURL = baseURL
    }

    func sendVerificationEmail(to user: User, on req: Request) async throws {
        guard let token = user.emailVerificationToken else {
            logger.warning("Mock: No verification token for user \(user.email)")
            return
        }

        let verificationLink = "\(baseURL)/auth/verify-email/\(token)"

        logger.notice("📧 Mock Email: Verification email to \(user.email)")
        logger.notice("   Verification link: \(verificationLink)")
        logger.notice("   Token: \(token)")
    }

    func sendPasswordResetEmail(to user: User, on req: Request) async throws {
        guard let token = user.passwordResetToken else {
            logger.warning("Mock: No reset token for user \(user.email)")
            return
        }

        let resetLink = "\(baseURL)/auth/reset-password?token=\(token)"

        logger.notice("📧 Mock Email: Password reset email to \(user.email)")
        logger.notice("   Reset link: \(resetLink)")
        logger.notice("   Token: \(token)")
    }
}


// MARK: - Email Service Configuration

extension Application {
    struct EmailServiceKey: StorageKey {
        typealias Value = EmailService
    }

    struct EmailServiceConfiguredKey: StorageKey {
        typealias Value = Bool
    }

    var emailService: EmailService? {
        get { storage[EmailServiceKey.self] }
        set { storage[EmailServiceKey.self] = newValue }
    }

    var isEmailServiceConfigured: Bool {
        storage[EmailServiceConfiguredKey.self] ?? false
    }

    func configureEmailService() throws {
        // Try to configure SMTP if environment variables are set
        if let smtpConfig = SMTPEmailService.Config.fromEnvironment() {
            emailService = SMTPEmailService(config: smtpConfig, logger: logger)
            storage[EmailServiceConfiguredKey.self] = true
            logger.info("✅ SMTP email service configured")
            logger.info("   Host: \(smtpConfig.hostname):\(smtpConfig.port)")
            logger.info("   From: \(smtpConfig.fromName) <\(smtpConfig.fromEmail)>")
        } else {
            // Fall back to mock email service in development
            let baseURL = Environment.get("BASE_URL") ?? "http://localhost:8080"
            emailService = MockEmailService(logger: logger, baseURL: baseURL)
            storage[EmailServiceConfiguredKey.self] = false
            logger.warning("⚠️ Using mock email service - emails will be logged only")
            logger.warning("   Set SMTP_HOST, SMTP_USERNAME, SMTP_PASSWORD for real email delivery")
        }
    }
}