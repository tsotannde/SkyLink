#!/usr/bin/env python3
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[2]
checks = r'''
import Foundation
@main struct Checks {
 static func main() throws {
  let suite = "skylink-consent-test-" + UUID().uuidString
  let defaults = UserDefaults(suiteName: suite)!
  defer { defaults.removePersistentDomain(forName: suite) }
  let store = TermsAgreementStore(defaults: defaults)
  precondition(!store.needsAgreement(accountID: "guest", isAnonymous: true))
  precondition(store.needsAgreement(accountID: "apple-user", isAnonymous: false))
  // Reading the requirement is not acceptance; dismissing/relaunching must ask again.
  precondition(TermsAgreementStore(defaults: defaults).needsAgreement(accountID: "apple-user", isAnonymous: false))
  let time = Date(timeIntervalSince1970: 100)
  store.accept(accountID: "apple-user", at: time)
  let restored = TermsAgreementStore(defaults: defaults)
  precondition(!restored.needsAgreement(accountID: "apple-user", isAnonymous: false))
  precondition(restored.needsAgreement(accountID: "different-user", isAnonymous: false))
  let data = defaults.data(forKey: "termsAgreement.apple-user")!
  let receipt = try JSONDecoder().decode(TermsAgreementStore.Receipt.self, from: data)
  precondition(receipt.acceptedAt == time && receipt.version == TermsAgreementStore.version)
  defaults.set(try JSONEncoder().encode(TermsAgreementStore.Receipt(version: "old", acceptedAt: time)), forKey: "termsAgreement.apple-user")
  precondition(restored.needsAgreement(accountID: "apple-user", isAnonymous: false))
  defaults.set(Data("invalid".utf8), forKey: "termsAgreement.apple-user")
  precondition(restored.needsAgreement(accountID: "apple-user", isAnonymous: false))
  print("PASS: first sign-in requires agreement; only acceptance persists; receipts are per account/version, survive reload, and exclude anonymous guests.")
 }
}
'''
with tempfile.TemporaryDirectory(prefix='skylink-consent-') as directory:
    scratch = Path(directory)
    (scratch/'TermsAgreementStore.swift').write_text((root/'SkyLink/Managers/TermsAgreementStore.swift').read_text())
    (scratch/'Checks.swift').write_text(checks)
    binary = scratch/'checks'
    subprocess.run(['swiftc', str(scratch/'TermsAgreementStore.swift'), str(scratch/'Checks.swift'), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
