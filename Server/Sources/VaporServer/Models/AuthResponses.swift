import Vapor

// MARK: - Request Models

struct LoginRequest: Content, Validatable {
    let username: String
    let password: String
    
    static func validations(_ validations: inout Validations) {
        validations.add("username", as: String.self, is: .email)
        validations.add("password", as: String.self, is: !.empty)
    }
}

struct RegisterRequest: Content, Validatable {
    let email: String
    let password: String
    let name: String
    
    static func validations(_ validations: inout Validations) {
        validations.add("email", as: String.self, is: .email)
        validations.add("password", as: String.self, is: .count(8...))
        validations.add("name", as: String.self, is: !.empty)
    }
}

struct RefreshTokenRequest: Content {
    let refreshToken: String
}

struct PasswordResetRequest: Content, Validatable {
    let email: String
    
    static func validations(_ validations: inout Validations) {
        validations.add("email", as: String.self, is: .email)
    }
}

struct PasswordResetConfirmRequest: Content, Validatable {
    let token: String
    let password: String
    
    static func validations(_ validations: inout Validations) {
        validations.add("token", as: String.self, is: !.empty)
        validations.add("password", as: String.self, is: .count(8...))
    }
}

// MARK: - Response Models (Ruby Server Format)

struct LoginResponse: Content {
    let token: String
    let user_id: UUID
    let refresh_token: String?
}

struct ValidationResponse: Content {
    let valid: Bool
    let user_id: UUID?
}

struct TokenResponse: Content {
    let access_token: String
    let token_type: String = "Bearer"
    let expires_in: Int = 900 // 15 minutes
    let refresh_token: String?
}

struct MessageResponse: Content {
    let message: String
}

struct ErrorResponse: Content {
    let error: String
    let message: String
    let code: String?
    let retry_after: Int?
    let unlock_time: Date?
}

// MARK: - API Response Models

struct APIResponse: Content {
    let message: String
    let user_id: UUID
    let timestamp: Date
}

// MARK: - Health Check Response

struct HealthResponse: Content {
    let status: String
    let timestamp: String
    let services: Services

    struct Services: Content {
        let database: Bool
        let email: Bool
        let redis: Bool
    }
}