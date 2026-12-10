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
        guard code == errSecSuccess, let data = result as? Data else { throw StudioIssue("Unlock your phone to open your account.") }
        return data
    }

    static func save(_ data: Data, as name: String) throws {
        let q = query(name)
        let attrs = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String: Any]
        var code = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if code == errSecItemNotFound {
            code = SecItemAdd(q.merging(attrs) { _, value in value } as CFDictionary, nil)
        }
        guard code == errSecSuccess else { throw StudioIssue("Your account could not be saved. Unlock your phone and try again.") }
    }
}

struct MemberIdentity: Codable, Equatable {
    let id: UUID
    let email: String?
    let suggestedName: String
    let salt: Data?
    let verifier: Data?
    var key: String { id.uuidString }

    // Older provider-only records have no password proof. They cannot open an email session.
    var supportsEmailSignIn: Bool {
        guard let email, !email.isEmpty, let salt, let verifier else { return false }
        return salt.count == 24 && verifier.count == 32
    }
}

private struct KeyringIndex: Codable {
    var members: [MemberIdentity] = []
    var active: UUID?
    var rehearsalProvisioned: Bool?
}

struct RehearsalAccounts: Decodable {
    let host: MemberIdentity
    let producer: MemberIdentity

    static let bundled: Self? = {
        guard let url = Bundle.main.url(forResource: "RehearsalAccounts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pair = try? JSONDecoder().decode(Self.self, from: data),
              pair.host.supportsEmailSignIn, pair.producer.supportsEmailSignIn else { return nil }
        return pair
    }()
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
    var knownAccounts: [MemberIdentity] { index.members.filter(\.supportsEmailSignIn) }
    var activeRehearsal: RehearsalAccounts? {
        guard let pair = RehearsalAccounts.bundled, let member,
              member.id == pair.host.id || member.id == pair.producer.id,
              index.members.contains(where: { $0.id == pair.host.id }),
              index.members.contains(where: { $0.id == pair.producer.id }) else { return nil }
        return pair
    }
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
            if index.rehearsalProvisioned != true, let pair = RehearsalAccounts.bundled {
                let examples = [pair.host, pair.producer]
                let conflicts = index.members.contains { member in
                    examples.contains { $0.id == member.id || $0.email == member.email }
                }
                if !conflicts { index.members.append(contentsOf: examples) }
                // Persist with the next normal Keychain write, including sign-in or deletion.
                index.rehearsalProvisioned = true
            } else if let host = RehearsalAccounts.bundled?.host,
                      let position = index.members.firstIndex(where: { $0.id == host.id }),
                      index.members[position] != host,
                      !index.members.contains(where: { $0.id != host.id && $0.email == host.email }) {
                var migrated = index
                migrated.members[position] = host
                try save(migrated)
            }
            if let active = index.active {
                if let identity = knownAccounts.first(where: { $0.id == active }) {
                    member = identity
                } else {
                    var signedOut = index
                    signedOut.active = nil
                    try save(signedOut)
                }
            }
            readable = true
        } catch { issue = error.localizedDescription }
        restoring = false
    }

    func enter(email rawEmail: String, password: String, registering: Bool) async {
        guard !working else { return }
        issue = nil
        working = true
        defer { working = false }
        do {
            guard readable else { throw StudioIssue("Your saved accounts are locked. Unlock your phone and reopen the app.") }
            let email = rawEmail.trimmed.lowercased()
            guard email.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil,
                  email.utf8.count <= 254, (8...128).contains(password.count)
            else { throw StudioIssue("Enter an email address and a password of 8–128 characters.") }
            let matchingAccounts = index.members.filter { $0.email?.trimmed.lowercased() == email }
            let existing = matchingAccounts.first(where: \.supportsEmailSignIn)
            if existing == nil && !matchingAccounts.isEmpty {
                throw StudioIssue("This account doesn't support email sign-in.")
            }
            if registering && existing != nil { throw StudioIssue("This email is already registered. Choose Sign in.") }
            let salt = try existing?.salt ?? PasswordProof.salt()
            let proof = try await Task.detached(priority: .userInitiated) {
                try PasswordProof.derive(password, salt: salt)
            }.value
            let identity: MemberIdentity
            if let existing {
                guard existing.verifier == proof else { throw StudioIssue("That password doesn’t match. Try again.") }
                identity = existing
            } else {
                identity = MemberIdentity(id: UUID(), email: email,
                                          suggestedName: String(email.prefix(while: { $0 != "@" }).prefix(32)), salt: salt, verifier: proof)
            }
            try activate(identity)
            issue = nil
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

    func signOut() {
        guard !working else { return }
        do {
            var next = index
            next.active = nil
            try save(next)
            member = nil
        } catch { issue = error.localizedDescription }
    }

    func delete(_ id: UUID, from library: StudioLibrary) {
        guard member?.id == id, !working else { return }
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                try await CommunityPublishing.close(id.uuidString)
                try ProtectedRecord.save(Data(id.uuidString.utf8), as: "deleting-member")
                try finishDeletion(id, library: library)
            } catch { library.notice = "Account deletion is incomplete. " + error.localizedDescription }
        }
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
