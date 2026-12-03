import Foundation

struct TermsAgreementStore {
    // Increment when the agreement shown to the user materially changes.
    static let version = "2026-11-09-v2"
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    struct Receipt: Codable {
        let version: String
        let acceptedAt: Date
    }

    func needsAgreement(accountID: String, isAnonymous: Bool) -> Bool {
        guard !isAnonymous, !accountID.isEmpty else { return false }
        guard let data = defaults.data(forKey: key(accountID)),
              let receipt = try? JSONDecoder().decode(Receipt.self, from: data) else { return true }
        return receipt.version != Self.version
    }

    func accept(accountID: String, at date: Date = Date()) {
        guard !accountID.isEmpty,
              let data = try? JSONEncoder().encode(Receipt(version: Self.version, acceptedAt: date)) else { return }
        defaults.set(data, forKey: key(accountID))
    }

    private func key(_ accountID: String) -> String { "termsAgreement.\(accountID)" }
}

struct TermsAgreementAccount: Identifiable {
    let id: String
}
