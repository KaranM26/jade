import Foundation
import CryptoKit
import CommonCrypto

/// Jade's encrypted on-device store.
///
/// This is a byte-compatible reimplementation of the envelope written by `web/app.html`
/// (`localEncryptSave` / `localUnlock`). It is the native app's **storage layer**, not a
/// one-off migration step — the same format is what `.finlybackup` files contain, so
/// importing a backup exported from the webview build is just `open(_:)` on its bytes.
///
/// The contract is documented and, more importantly, *measured* in
/// `docs/plans/MIGRATION_GATE_native_store.md`. The authoritative test fixture is
/// `scratchpad/migration_vectors.json`, generated from `web/app.html` itself.
public enum JadeStore {

    // MARK: - Envelope

    /// The on-disk shape: `{v, salt, iv, ct}` with all three binary fields base64.
    /// Identical in `localStorage["finly_store_<uid>"]` and in a `.finlybackup` file.
    public struct Envelope: Codable, Sendable, Equatable {
        public let v: Int
        /// PBKDF2 rounds. Absent in v1, which predates the field and is always
        /// 150,000; present and authoritative in v2.
        public let it: Int?
        public let salt: String
        public let iv: String
        public let ct: String

        public init(v: Int = 1, it: Int? = nil, salt: String, iv: String, ct: String) {
            self.v = v
            self.it = it
            self.salt = salt
            self.iv = iv
            self.ct = ct
        }

        /// The rounds this envelope was actually sealed with.
        ///
        /// v1 answers with the constant it was written with — never the current
        /// default, or every old store breaks the day the default moves. v2 with
        /// a count outside a sane band is treated as CORRUPT rather than clamped:
        /// silently using a different number just produces a wrong key and an
        /// indistinguishable "wrong passphrase".
        public var rounds: Int? {
            if v == 1 { return deviceRounds }
            guard let n = it, n >= 50_000, n <= 5_000_000 else { return nil }
            return n
        }
    }

    public enum StoreError: Error, Equatable {
        case malformedEnvelope(String)
        case unsupportedVersion(Int)
        /// Wrong secret, or the ciphertext/tag was tampered with. AES-GCM fails closed —
        /// there is no partial decrypt, so this is the only failure the caller ever sees.
        case decryptionFailed
        case keyDerivationFailed(Int32)
    }

    // MARK: - Parameters (must match web/app.html exactly)

    /// v1, the at-rest store: PBKDF2-HMAC-SHA256, 150,000 rounds, 256-bit output.
    /// Ample against a random 32-byte device secret.
    public static let deviceRounds = 150_000
    /// v2, the portable backup: sealed with a PASSPHRASE, which has a tiny
    /// fraction of that entropy, so the work factor carries the difference.
    /// OWASP's PBKDF2-SHA256 figure. Written into the envelope, so raising it
    /// later does not orphan files already on disk.
    public static let passphraseRounds = 600_000
    static let keyBytes = 32
    static let saltBytes = 16
    static let nonceBytes = 12
    static let tagBytes = 16

    // MARK: - Key derivation

    /// Derives the AES-GCM key from the base64 device secret.
    ///
    /// Note the subtlety that breaks naive ports: the secret is fed to PBKDF2 as the **UTF-8
    /// bytes of its base64 string**, not as the 32 raw bytes it decodes to. That is what
    /// `new TextEncoder().encode(pass)` does on the JS side, and getting it wrong yields a
    /// key that is wrong but perfectly plausible-looking.
    static func deriveKey(secret: String, salt: Data, rounds: Int = deviceRounds) throws -> SymmetricKey {
        let secretBytes = Array(secret.utf8)
        var derived = [UInt8](repeating: 0, count: keyBytes)

        let status = salt.withUnsafeBytes { saltPtr -> Int32 in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                secretBytes.map { Int8(bitPattern: $0) }, secretBytes.count,
                saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(rounds),
                &derived, keyBytes
            )
        }
        guard status == kCCSuccess else { throw StoreError.keyDerivationFailed(status) }
        return SymmetricKey(data: Data(derived))
    }

    // MARK: - Open

    /// Decrypts an envelope and returns the raw plaintext bytes — `utf8(JSON.stringify(db))`.
    ///
    /// Returns `Data`, not `String`, on purpose: the caller should hand these bytes straight
    /// to `JSONDecoder`. Round-tripping through `String` is where non-ASCII merchant names
    /// get mangled.
    public static func open(envelope: Envelope, secret: String) throws -> Data {
        guard envelope.v == 1 || envelope.v == 2 else { throw StoreError.unsupportedVersion(envelope.v) }
        guard let rounds = envelope.rounds else {
            throw StoreError.malformedEnvelope("iteration count is missing or out of range")
        }

        guard let salt = Data(base64Encoded: envelope.salt), salt.count == saltBytes else {
            throw StoreError.malformedEnvelope("salt must be \(saltBytes) bytes")
        }
        guard let iv = Data(base64Encoded: envelope.iv), iv.count == nonceBytes else {
            throw StoreError.malformedEnvelope("iv must be \(nonceBytes) bytes")
        }
        guard let ct = Data(base64Encoded: envelope.ct), ct.count > tagBytes else {
            throw StoreError.malformedEnvelope("ct missing or shorter than its GCM tag")
        }

        // WebCrypto appends the 16-byte GCM tag to the ciphertext; CryptoKit wants them apart.
        let body = ct.prefix(ct.count - tagBytes)
        let tag = ct.suffix(tagBytes)

        let key = try deriveKey(secret: secret, salt: salt, rounds: rounds)
        do {
            let box = try AES.GCM.SealedBox(
                nonce: try AES.GCM.Nonce(data: iv),
                ciphertext: body,
                tag: tag
            )
            return try AES.GCM.open(box, using: key)
        } catch {
            throw StoreError.decryptionFailed
        }
    }

    /// Convenience for a `.finlybackup` file or a raw `localStorage` string — both are the
    /// same JSON envelope.
    public static func open(rawEnvelopeJSON: Data, secret: String) throws -> Data {
        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: rawEnvelopeJSON)
        } catch {
            throw StoreError.malformedEnvelope("not a Jade envelope: \(error)")
        }
        return try open(envelope: envelope, secret: secret)
    }

    // MARK: - Seal

    /// Encrypts plaintext into an envelope the **webview build can still open**.
    ///
    /// Keeping this direction working is what lets the native app and the Capacitor build
    /// coexist during the rewrite instead of forcing a cutover.
    ///
    /// A fresh salt and nonce are generated per save, matching `localEncryptSave()`. Never
    /// reuse a nonce under the same key.
    public static func seal(plaintext: Data, secret: String, version: Int = 1) throws -> Envelope {
        let rounds = version == 2 ? passphraseRounds : deviceRounds
        var salt = Data(count: saltBytes)
        salt.withUnsafeMutableBytes { _ = SecRandomCopyBytes(kSecRandomDefault, saltBytes, $0.baseAddress!) }

        let key = try deriveKey(secret: secret, salt: salt, rounds: rounds)
        let nonce = AES.GCM.Nonce()  // 12 bytes
        let box = try AES.GCM.seal(plaintext, using: key, nonce: nonce)

        return Envelope(
            v: version,
            it: version == 2 ? rounds : nil,
            salt: salt.base64EncodedString(),
            iv: Data(nonce).base64EncodedString(),
            ct: (box.ciphertext + box.tag).base64EncodedString()  // tag appended, as WebCrypto does
        )
    }

    // MARK: - Where things live

    /// Key names owned by the webview build. Kept here so the native side never guesses.
    public enum Keys {
        public static func store(uid: String) -> String { "finly_store_\(uid)" }
        public static func secretFallback(uid: String) -> String { "finly_k_\(uid)" }
        public static func biometricFlag(uid: String) -> String { "finly_bio_\(uid)" }

        /// The `@capgo/capacitor-native-biometric` Keychain service the device secret sits
        /// under when the user opted into Face ID. `username` is the Supabase uid,
        /// `password` is the base64 secret.
        public static let keychainServer = "finly.local"
    }
}
