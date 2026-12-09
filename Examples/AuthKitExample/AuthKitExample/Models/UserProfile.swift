import Foundation

struct UserProfile: Codable, Equatable {
    let id: Int
    let username: String
    let email: String
    let isAdmin: Bool
    
    enum CodingKeys: String, CodingKey {
        case id
        case username
        case email
        case isAdmin = "is_admin"
    }
}

struct UserList: Codable {
    let users: [UserProfile]
}