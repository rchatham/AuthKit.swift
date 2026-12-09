import Vapor
import SwiftSMTP

/// Production-ready SMTP email service supporting various providers
struct SMTPEmailService: EmailService {
    let smtp: SMTP
    let fromEmail: String
    let fromName: String
    let baseURL: String
    let logger: Logger

    /// SMTP configuration from environment variables
    struct Config {
        let hostname: String
        let port: Int32
        let email: String
        let password: String
        let fromEmail: String
        let fromName: String
        let baseURL: String
        let useTLS: Bool

        /// Create configuration from environment variables
        /// Required: SMTP_HOST, SMTP_USERNAME, SMTP_PASSWORD
        /// Optional: SMTP_PORT (default 587), SMTP_FROM_EMAIL, SMTP_FROM_NAME, BASE_URL, SMTP_USE_TLS
        static func fromEnvironment() -> Config? {
            guard let hostname = Environment.get("SMTP_HOST"),
                  let email = Environment.get("SMTP_USERNAME"),
                  let password = Environment.get("SMTP_PASSWORD") else {
                return nil
            }

            let port = Environment.get("SMTP_PORT").flatMap { Int32($0) } ?? 587
            let fromEmail = Environment.get("SMTP_FROM_EMAIL") ?? email
            let fromName = Environment.get("SMTP_FROM_NAME") ?? "Auth Server"
            let baseURL = Environment.get("BASE_URL") ?? "http://localhost:8080"
            let useTLS = Environment.get("SMTP_USE_TLS")?.lowercased() != "false"

            return Config(
                hostname: hostname,
                port: port,
                email: email,
                password: password,
                fromEmail: fromEmail,
                fromName: fromName,
                baseURL: baseURL,
                useTLS: useTLS
            )
        }

        /// Pre-configured settings for common email providers
        enum Provider {
            case sendgrid
            case mailgun
            case ses(region: String)
            case generic

            var defaultPort: Int32 {
                switch self {
                case .sendgrid, .mailgun, .ses, .generic:
                    return 587
                }
            }

            var hostname: String? {
                switch self {
                case .sendgrid:
                    return "smtp.sendgrid.net"
                case .mailgun:
                    return "smtp.mailgun.org"
                case .ses(let region):
                    return "email-smtp.\(region).amazonaws.com"
                case .generic:
                    return nil
                }
            }
        }
    }

    init(config: Config, logger: Logger) {
        self.smtp = SMTP(
            hostname: config.hostname,
            email: config.email,
            password: config.password,
            port: config.port,
            tlsMode: config.useTLS ? .requireSTARTTLS : .normal,
            tlsConfiguration: nil,
            authMethods: [.cramMD5, .login, .plain],
            domainName: config.hostname,
            timeout: 30
        )
        self.fromEmail = config.fromEmail
        self.fromName = config.fromName
        self.baseURL = config.baseURL
        self.logger = logger
    }

    func sendVerificationEmail(to user: User, on req: Request) async throws {
        guard let token = user.emailVerificationToken else {
            logger.error("No verification token for user \(user.email)")
            throw Abort(.internalServerError, reason: "No verification token available")
        }

        let verificationLink = "\(baseURL)/auth/verify-email/\(token)"

        let html = EmailTemplates.verificationEmail(
            userName: user.name,
            verificationLink: verificationLink
        )

        try await sendEmail(
            to: user.email,
            subject: "Verify Your Email Address",
            html: html
        )

        logger.info("Verification email sent to \(user.email)")
    }

    func sendPasswordResetEmail(to user: User, on req: Request) async throws {
        guard let token = user.passwordResetToken else {
            logger.error("No password reset token for user \(user.email)")
            throw Abort(.internalServerError, reason: "No reset token available")
        }

        let resetLink = "\(baseURL)/auth/reset-password?token=\(token)"

        let html = EmailTemplates.passwordResetEmail(
            userName: user.name,
            resetLink: resetLink
        )

        try await sendEmail(
            to: user.email,
            subject: "Reset Your Password",
            html: html
        )

        logger.info("Password reset email sent to \(user.email)")
    }

    private func sendEmail(to recipient: String, subject: String, html: String) async throws {
        let from = Mail.User(name: fromName, email: fromEmail)
        let to = Mail.User(email: recipient)

        let mail = Mail(
            from: from,
            to: [to],
            subject: subject,
            text: html.strippingHTMLTags(),
            attachments: [
                Attachment(
                    htmlContent: html
                )
            ]
        )

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            smtp.send(mail) { error in
                if let error = error {
                    self.logger.error("Failed to send email to \(recipient): \(error)")
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}

// MARK: - Email Templates

enum EmailTemplates {
    static func verificationEmail(userName: String, verificationLink: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>Verify Your Email</title>
            <style>
                body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; line-height: 1.6; color: #333; max-width: 600px; margin: 0 auto; padding: 20px; }
                .container { background: #f9f9f9; border-radius: 8px; padding: 30px; }
                .header { text-align: center; margin-bottom: 30px; }
                .header h1 { color: #2c3e50; margin: 0; }
                .content { background: white; border-radius: 8px; padding: 30px; }
                .button { display: inline-block; background: #3498db; color: white; padding: 12px 30px; text-decoration: none; border-radius: 5px; margin: 20px 0; }
                .button:hover { background: #2980b9; }
                .footer { text-align: center; margin-top: 30px; font-size: 12px; color: #666; }
                .link { word-break: break-all; color: #3498db; }
            </style>
        </head>
        <body>
            <div class="container">
                <div class="header">
                    <h1>Email Verification</h1>
                </div>
                <div class="content">
                    <p>Hello \(userName),</p>
                    <p>Thank you for registering! Please verify your email address by clicking the button below:</p>
                    <p style="text-align: center;">
                        <a href="\(verificationLink)" class="button">Verify Email Address</a>
                    </p>
                    <p>Or copy and paste this link into your browser:</p>
                    <p class="link">\(verificationLink)</p>
                    <p>This link will expire in 24 hours.</p>
                    <p>If you didn't create an account, you can safely ignore this email.</p>
                </div>
                <div class="footer">
                    <p>This is an automated message. Please do not reply.</p>
                </div>
            </div>
        </body>
        </html>
        """
    }

    static func passwordResetEmail(userName: String, resetLink: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>Reset Your Password</title>
            <style>
                body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; line-height: 1.6; color: #333; max-width: 600px; margin: 0 auto; padding: 20px; }
                .container { background: #f9f9f9; border-radius: 8px; padding: 30px; }
                .header { text-align: center; margin-bottom: 30px; }
                .header h1 { color: #2c3e50; margin: 0; }
                .content { background: white; border-radius: 8px; padding: 30px; }
                .button { display: inline-block; background: #e74c3c; color: white; padding: 12px 30px; text-decoration: none; border-radius: 5px; margin: 20px 0; }
                .button:hover { background: #c0392b; }
                .footer { text-align: center; margin-top: 30px; font-size: 12px; color: #666; }
                .link { word-break: break-all; color: #3498db; }
                .warning { background: #fff3cd; border: 1px solid #ffeeba; color: #856404; padding: 10px; border-radius: 5px; margin: 15px 0; }
            </style>
        </head>
        <body>
            <div class="container">
                <div class="header">
                    <h1>Password Reset</h1>
                </div>
                <div class="content">
                    <p>Hello \(userName),</p>
                    <p>We received a request to reset your password. Click the button below to create a new password:</p>
                    <p style="text-align: center;">
                        <a href="\(resetLink)" class="button">Reset Password</a>
                    </p>
                    <p>Or copy and paste this link into your browser:</p>
                    <p class="link">\(resetLink)</p>
                    <p>This link will expire in 1 hour.</p>
                    <div class="warning">
                        <strong>Security Notice:</strong> If you didn't request a password reset, please ignore this email. Your password will remain unchanged.
                    </div>
                </div>
                <div class="footer">
                    <p>This is an automated message. Please do not reply.</p>
                </div>
            </div>
        </body>
        </html>
        """
    }
}

// MARK: - String Extension for HTML Stripping

extension String {
    /// Strip HTML tags from string using regex (server-safe, no AppKit/UIKit dependency)
    func strippingHTMLTags() -> String {
        // Remove HTML tags
        var result = self.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)

        // Decode common HTML entities
        let entities: [(String, String)] = [
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&#39;", "'"),
            ("&nbsp;", " "),
            ("&ndash;", "-"),
            ("&mdash;", "—"),
        ]

        for (entity, char) in entities {
            result = result.replacingOccurrences(of: entity, with: char)
        }

        // Collapse multiple whitespace into single space
        result = result.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
