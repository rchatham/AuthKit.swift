import SwiftUI
import AuthKit
import AuthKitUI

struct ProfileView: View {
    @StateObject private var profileViewModel: ProfileViewModel
    @ObservedObject private var authViewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss
    
    init(authViewModel: AuthViewModel, profileService: ProfileService) {
        self.authViewModel = authViewModel
        self._profileViewModel = StateObject(wrappedValue: ProfileViewModel(
            profileService: profileService,
            authViewModel: authViewModel
        ))
    }
    
    private var backgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.1) : Color(white: 0.95)
    }
    
    var body: some View {
        #if os(macOS)
        VStack {
            // Header
            HStack {
                Text("Profile")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Spacer()
                
                HStack(spacing: 12) {
                    Button(action: {
                        profileViewModel.refreshProfile()
                    }) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!profileViewModel.isAuthenticated)
                    
                    Button(action: {
                        dismiss()
                    }) {
                        Label("Close", systemImage: "xmark.circle.fill")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal)
            .padding(.top)
            
            ScrollView {
                VStack(spacing: 20) {
                    // Profile section - requires authentication
                    ProfileInfoSection(profileViewModel: profileViewModel, authViewModel: authViewModel)
                    
                    // Admin section - requires admin privileges
                    AdminSection(profileViewModel: profileViewModel, authViewModel: authViewModel)
                }
                .padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(backgroundColor)
        #else
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Profile section - requires authentication
                    ProfileInfoSection(profileViewModel: profileViewModel, authViewModel: authViewModel)
                    
                    // Admin section - requires admin privileges
                    AdminSection(profileViewModel: profileViewModel, authViewModel: authViewModel)
                }
                .padding()
            }
            .navigationTitle("Profile")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("Refresh") {
                        profileViewModel.refreshProfile()
                    }
                    .disabled(!profileViewModel.isAuthenticated)
                }
            }
        }
        #endif
    }
}

struct ProfileInfoSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @ObservedObject var authViewModel: AuthViewModel
    @Environment(\.colorScheme) var colorScheme
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color(white: 0.98)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("User Profile")
                .font(.headline)
            
            if profileViewModel.isLoading && profileViewModel.userProfile == nil {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Loading profile...")
                        .foregroundColor(.secondary)
                }
            } else if let profile = profileViewModel.userProfile {
                ProfileCard(profile: profile)
            } else if let error = profileViewModel.errorMessage {
                ErrorView(message: error) {
                    profileViewModel.refreshProfile()
                }
            }
        }
        .authRequired(authViewModel) {
            ProfileUnauthenticatedView()
        }
        .padding()
        .background(sectionBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.accentColor.opacity(0.2), lineWidth: 1)
        )
    }
}

struct ProfileCard: View {
    let profile: UserProfile
    @Environment(\.colorScheme) var colorScheme
    
    private var cardBackground: Color {
        colorScheme == .dark ? Color(white: 0.2) : Color.white
    }
    
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.3) : Color(white: 0.85)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.accentColor)
                
                VStack(alignment: .leading) {
                    Text(profile.username)
                        .font(.title2)
                        .fontWeight(.semibold)
                    
                    Text("ID: \(profile.id)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                if profile.isAdmin {
                    AdminBadge()
                }
            }
            
            Divider()
            
            VStack(alignment: .leading, spacing: 4) {
                InfoRow(label: "Email", value: profile.email, icon: "envelope")
                InfoRow(label: "Role", value: profile.isAdmin ? "Administrator" : "User", icon: "person.badge.key")
            }
        }
        .padding()
        .background(cardBackground)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(borderColor, lineWidth: 1)
        )
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    let icon: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.accentColor)
                .frame(width: 20)
            
            Text("\(label):")
                .fontWeight(.medium)
            
            Text(value)
                .foregroundColor(.secondary)
            
            Spacer()
        }
    }
}

struct AdminBadge: View {
    var body: some View {
        Text("ADMIN")
            .font(.caption)
            .fontWeight(.bold)
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.red)
            .cornerRadius(4)
    }
}

struct AdminSection: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @ObservedObject var authViewModel: AuthViewModel
    @State private var showingUserList = false
    @Environment(\.colorScheme) var colorScheme
    
    private var sectionBackground: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color(white: 0.98)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Admin Functions")
                .font(.headline)
            
            Button(action: {
                showingUserList = true
                profileViewModel.refreshUsers()
            }) {
                HStack {
                    Image(systemName: "person.3.fill")
                    Text("View All Users")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.orange)
            .disabled(profileViewModel.isLoading)
        }
        .authRequired(authViewModel, requiresAuth: profileViewModel.userProfile?.isAdmin == true) {
            AdminUnauthenticatedView()
        }
        .padding()
        .background(sectionBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
        .sheet(isPresented: $showingUserList) {
            UserListView(profileViewModel: profileViewModel)
        }
    }
}

struct UserListView: View {
    @ObservedObject var profileViewModel: ProfileViewModel
    @Environment(\.presentationMode) var presentationMode
    @Environment(\.colorScheme) var colorScheme
    @State private var searchText = ""
    
    private var backgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.1) : Color(white: 0.95)
    }
    
    private var secondaryBackgroundColor: Color {
        colorScheme == .dark ? Color(white: 0.15) : Color.white
    }
    
    private var filteredUsers: [UserProfile] {
        if searchText.isEmpty {
            return profileViewModel.users
        }
        return profileViewModel.users.filter { user in
            user.username.localizedCaseInsensitiveContains(searchText) ||
            user.email.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("All Users")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Spacer()
                
                HStack(spacing: 12) {
                    Button(action: {
                        profileViewModel.refreshUsers()
                    }) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        Label("Close", systemImage: "xmark.circle.fill")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
            .background(secondaryBackgroundColor)
            
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search users...", text: $searchText)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            .padding(.horizontal)
            .padding(.bottom, 10)
            .background(secondaryBackgroundColor)
            
            Divider()
            
            // Content
            if profileViewModel.isLoading {
                VStack {
                    ProgressView()
                        .scaleEffect(1.5)
                        .padding(.bottom, 8)
                    Text("Loading users...")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(backgroundColor)
            } else if filteredUsers.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "person.2.slash")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text(searchText.isEmpty ? "No users found" : "No users match '\(searchText)'")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(backgroundColor)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(filteredUsers, id: \.id) { user in
                            UserRowEnhanced(user: user)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .background(backgroundColor)
            }
            
            if let error = profileViewModel.errorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(error)
                        .foregroundColor(.red)
                }
                .padding()
                .background(Color.red.opacity(0.1))
            }
        }
        .frame(minWidth: 600, minHeight: 500)
        .background(backgroundColor)
        #else
        NavigationView {
            VStack {
                if profileViewModel.isLoading {
                    ProgressView("Loading users...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if profileViewModel.users.isEmpty {
                    Text("No users found")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(profileViewModel.users, id: \.id) { user in
                        UserRow(user: user)
                    }
                    #if os(iOS)
                    .listStyle(InsetGroupedListStyle())
                    #else
                    .listStyle(InsetListStyle())
                    #endif
                }
                
                if let error = profileViewModel.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .padding()
                }
            }
            .navigationTitle("All Users")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                
                ToolbarItem(placement: .automatic) {
                    Button("Refresh") {
                        profileViewModel.refreshUsers()
                    }
                }
            }
        }
        #endif
    }
}

struct UserRow: View {
    let user: UserProfile
    
    var body: some View {
        HStack {
            Image(systemName: "person.circle")
                .foregroundColor(.accentColor)
            
            VStack(alignment: .leading) {
                Text(user.username)
                    .fontWeight(.medium)
                
                Text(user.email)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if user.isAdmin {
                AdminBadge()
            }
        }
        .padding(.vertical, 4)
        #if os(iOS)
        .listRowBackground(Color.clear)
        #endif
    }
}

#if os(macOS)
struct UserRowEnhanced: View {
    let user: UserProfile
    @State private var isHovered = false
    @Environment(\.colorScheme) var colorScheme
    
    private var rowBackground: Color {
        if isHovered {
            return colorScheme == .dark ? Color(white: 0.2) : Color(white: 0.96)
        }
        return colorScheme == .dark ? Color(white: 0.15) : Color.white
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Avatar
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.1))
                    .frame(width: 48, height: 48)
                
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.accentColor)
            }
            
            // User info
            VStack(alignment: .leading, spacing: 4) {
                Text(user.username)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text(user.email)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // User ID
            Text("ID: \(user.id)")
                .font(.system(size: 12))
                .foregroundColor(Color.secondary.opacity(0.7))
            
            // Admin badge
            if user.isAdmin {
                AdminBadgeEnhanced()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(rowBackground)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.1)) {
                isHovered = hovering
            }
        }
    }
}

struct AdminBadgeEnhanced: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "shield.fill")
                .font(.system(size: 12))
            Text("ADMIN")
                .font(.system(size: 11, weight: .bold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            LinearGradient(
                colors: [Color.red, Color.red.opacity(0.8)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .cornerRadius(6)
    }
}
#endif

struct ProfileUnauthenticatedView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.circle.fill")
                .font(.system(size: 50))
                .foregroundColor(.accentColor)
            
            Text("Profile Access Required")
                .font(.headline)
            
            Text("Please log in to view your profile information.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

struct AdminUnauthenticatedView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.shield")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text("Admin Access Required")
                .font(.headline)
            
            Text("Administrator privileges are required to access this section.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

struct ErrorView: View {
    let message: String
    let onRetry: () -> Void
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 30))
                .foregroundColor(.red)
            
            Text("Error")
                .font(.headline)
            
            Text(message)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button("Retry") {
                onRetry()
            }
            #if os(macOS)
            .buttonStyle(.borderedProminent)
            #else
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.accentColor)
            .cornerRadius(6)
            #endif
        }
        .padding()
    }
}

#Preview {
    let config = try! AuthConfig(
        baseURL: URL(string: "http://localhost:4567")!,
        endpoints: TestServerConfiguration.endpoints
    )
    let client = AuthClient(config: config)
    let manager = AuthManager(client: client, storage: KeychainTokenStorage())
    let authViewModel = AuthViewModel(authManager: manager)
    let profileService = ProfileService(baseURL: URL(string: "http://localhost:4567")!)

    ProfileView(authViewModel: authViewModel, profileService: profileService)
}
