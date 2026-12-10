import AuthenticationServices
import Combine
import CommonCrypto
import Foundation
import Security

enum ProtectedRecord {
    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.funchan666.lulu") + ".identity",
         kSecAttrAccount as String: name]
    }

    static func load(_ name: String) throws -> Data? {
        var q = query(name)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let code = SecItemCopyMatching(q as CFDictionary, &result)
        if code == errSecItemNotFound { return nil }
        guard code == errSecSuccess, let data = result as? Data else { throw StudioIssue("Unlock your device to open your account.") }
        return data
    }

    static func save(_ data: Data, as name: String) throws {
        let q = query(name)
        let attrs = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String: Any]
        var code = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if code == errSecItemNotFound {
            code = SecItemAdd(q.merging(attrs) { _, value in value } as CFDictionary, nil)
        }
        guard code == errSecSuccess else { throw StudioIssue("Your account could not be saved. Unlock your device and try again.") }
    }
}

struct MemberIdentity: Codable, Equatable {
    let id: UUID
    let email: String?
    let appleUser: String?
    let suggestedName: String
    let salt: Data?
    let verifier: Data?
    var key: String { id.uuidString }
}

private struct KeyringIndex: Codable {
    var members: [MemberIdentity] = []
    var active: UUID?
}

private enum PasswordProof {
    static func salt() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 24)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw StudioIssue("Please try creating your account again.") }
        return Data(bytes)
    }

    static func derive(_ password: String, salt: Data) throws -> Data {
        let raw = Array(salt)
        var bytes = [UInt8](repeating: 0, count: 32)
        let count = bytes.count
        let status = password.withCString { chars in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), chars, password.utf8.count, raw, raw.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &bytes, count)
        }
        guard status == kCCSuccess else { throw StudioIssue("Your password could not be checked. Try again.") }
        return Data(bytes)
    }
}

@MainActor final class AccessDesk: ObservableObject {
    @Published private(set) var member: MemberIdentity?
    @Published private(set) var restoring = true
    @Published private(set) var working = false
    @Published var issue: String?
    private var index = KeyringIndex()
    @Published var entryEmail: String?
    var knownAccounts: [MemberIdentity] { index.members }
    func switchAccount(email: String?) {
        signOut()
        if member == nil { entryEmail = email ?? "" }
    }
    private var readable = false

    func restore() async {
        guard restoring else { return }
        do {
            if let data = try ProtectedRecord.load("members-v1") {
                index = try JSONDecoder().decode(KeyringIndex.self, from: data)
            }
            readable = true
            member = index.members.first { $0.id == index.active }
            await validateApple()
        } catch { issue = error.localizedDescription }
        restoring = false
    }

    func enter(email rawEmail: String, password: String, registering: Bool) async {
        guard !working else { return }
        working = true
        defer { working = false }
        do {
            guard readable else { throw StudioIssue("Your saved accounts are locked. Unlock this device and reopen Lulu.") }
            let email = rawEmail.trimmed.lowercased()
            guard email.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil,
                  email.utf8.count <= 254, (8...128).contains(password.count)
            else { throw StudioIssue("Enter an email address and a password of 8–128 characters.") }
            let existing = index.members.first { $0.appleUser == nil && $0.email == email }
            if registering && existing != nil { throw StudioIssue("This email is already registered on this device. Choose Sign in.") }
            if !registering && existing == nil { throw StudioIssue("This account isn't on this device. Choose Create account to register.") }
            let salt = try existing?.salt ?? PasswordProof.salt()
            let proof = try await Task.detached(priority: .userInitiated) {
                try PasswordProof.derive(password, salt: salt)
            }.value
            let identity: MemberIdentity
            if let existing {
                guard existing.verifier == proof else { throw StudioIssue("That password doesn’t match this local account.") }
                identity = existing
            } else {
                identity = MemberIdentity(id: UUID(), email: email, appleUser: nil,
                                          suggestedName: String(email.prefix(while: { $0 != "@" }).prefix(32)), salt: salt, verifier: proof)
            }
            try activate(identity)
        } catch { issue = error.localizedDescription }
    }

    func apple(_ result: Result<ASAuthorization, Error>) {
        guard !working else { return }
        do {
            guard readable else { throw StudioIssue("Unlock this device and reopen Lulu to continue.") }
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  !credential.user.isEmpty else { throw StudioIssue("Apple didn’t return an account identifier.") }
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }?.trimmed ?? ""
            let identity = index.members.first { $0.appleUser == credential.user }
                ?? MemberIdentity(id: UUID(), email: credential.email, appleUser: credential.user,
                                  suggestedName: name.isEmpty ? "New listener" : name, salt: nil, verifier: nil)
            try activate(identity)
        } catch let e as ASAuthorizationError where e.code == .canceled {
            return
        } catch { issue = error.localizedDescription }
    }

    private func activate(_ identity: MemberIdentity) throws {
        var next = index
        if !next.members.contains(where: { $0.id == identity.id }) { next.members.append(identity) }
        next.active = identity.id
        try save(next)
        entryEmail = nil
        member = identity
    }

    @discardableResult func validateApple() async -> String {
        guard let current = member, let identifier = current.appleUser else { return "No Apple credential for this account." }
        let result: ASAuthorizationAppleIDProvider.CredentialState? = await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: identifier) { state, error in
                continuation.resume(returning: error == nil ? state : nil)
            }
        }
        guard member?.id == current.id else { return "Account changed." }
        guard let result else { return "Apple could not verify the credential right now. Try again." }
        guard result != .authorized else { return "Apple confirmed this credential." }
        signOut()
        return "Sign in with Apple again."
    }

    func signOut() {
        do {
            var next = index
            next.active = nil
            try save(next)
            member = nil
        } catch { issue = error.localizedDescription }
    }

    func delete(_ id: UUID, from library: StudioLibrary) {
        guard member?.id == id else { return }
        do {
            // Keep the deletion intent until both protected stores have committed.
            try ProtectedRecord.save(Data(id.uuidString.utf8), as: "deleting-member")
            try finishDeletion(id, library: library)
        } catch { issue = error.localizedDescription }
    }

    func resumeDeletion(in library: StudioLibrary) {
        guard readable else { return }
        do {
            if let token = try ProtectedRecord.load("deleting-member"),
               let text = String(data: token, encoding: .utf8), let id = UUID(uuidString: text) {
                try finishDeletion(id, library: library)
            }
        } catch { issue = error.localizedDescription }
    }

    private func finishDeletion(_ id: UUID, library: StudioLibrary) throws {
        try library.erase(id.uuidString)
        var next = index
        next.members.removeAll { $0.id == id }
        if next.active == id { next.active = nil }
        try save(next)
        if member?.id == id { member = nil }
        try ProtectedRecord.save(Data(), as: "deleting-member")
    }

    private func save(_ next: KeyringIndex) throws {
        try ProtectedRecord.save(try JSONEncoder().encode(next), as: "members-v1")
        index = next
    }
}
