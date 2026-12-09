import Vapor
import Foundation

/// Background email queue to prevent email sending from blocking HTTP requests
actor EmailQueue {
    private let app: Application
    private var isProcessing = false

    struct EmailJob: Sendable {
        let id: UUID
        let type: EmailType
        let user: User.EmailData
        let timestamp: Date

        enum EmailType: Sendable {
            case verification(token: String)
            case passwordReset(token: String)
        }
    }

    init(app: Application) {
        self.app = app
    }

    /// Queue an email for background delivery
    func enqueue(_ job: EmailJob) {
        app.logger.info("[EmailQueue] Enqueued \(job.type) email for \(job.user.email)")

        // Process the email in the background
        Task.detached {  [app] in
            await self.processEmail(job, app: app)
        }
    }

    private func processEmail(_ job: EmailJob, app: Application) async {
        guard let emailService = app.emailService else {
            app.logger.warning("[EmailQueue] No email service configured, skipping email")
            return
        }

        do {
            // Create a temporary user object for email service
            let user = User(
                id: job.user.id,
                email: job.user.email,
                name: job.user.name,
                passwordHash: "" // Not needed for emails
            )

            switch job.type {
            case .verification(let token):
                user.emailVerificationToken = token
                // Create a fake request for email service
                try await withFakeRequest(app: app) { req in
                    try await emailService.sendVerificationEmail(to: user, on: req)
                }

            case .passwordReset(let token):
                user.passwordResetToken = token
                try await withFakeRequest(app: app) { req in
                    try await emailService.sendPasswordResetEmail(to: user, on: req)
                }
            }

            app.logger.info("[EmailQueue] Successfully sent \(job.type) email to \(job.user.email)")
        } catch {
            app.logger.error("[EmailQueue] Failed to send email to \(job.user.email): \(error)")
            // In production, you might want to retry or store failed emails
        }
    }

    /// Create a minimal request object for email services that need it
    private func withFakeRequest(app: Application, _ closure: (Request) async throws -> Void) async throws {
        let request = Request(
            application: app,
            method: .GET,
            url: URI(string: "/"),
            on: app.eventLoopGroup.next()
        )
        try await closure(request)
    }
}

// MARK: - User Email Data

extension User {
    struct EmailData: Sendable {
        let id: UUID
        let email: String
        let name: String
    }

    var emailData: EmailData {
        EmailData(id: id!, email: email, name: name)
    }
}

// MARK: - Application Extension

struct EmailQueueKey: StorageKey {
    typealias Value = EmailQueue
}

extension Application {
    var emailQueue: EmailQueue {
        get {
            if let existing = storage[EmailQueueKey.self] {
                return existing
            }
            let queue = EmailQueue(app: self)
            storage[EmailQueueKey.self] = queue
            return queue
        }
        set {
            storage[EmailQueueKey.self] = newValue
        }
    }
}

extension Request {
    var emailQueue: EmailQueue {
        application.emailQueue
    }
}
