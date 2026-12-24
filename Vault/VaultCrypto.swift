import CommonCrypto
import CryptoKit
import Foundation
import Security

enum VaultCrypto {
    static func random(_ count: Int) throws -> Data {
        guard count > 0 else { throw StoreError.unavailable }
        var bytes = Data(count: count)
        let status = bytes.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!)
        }
        guard status == errSecSuccess else { throw StoreError.unavailable }
        return bytes
    }

    static func normalize(_ words: String) -> String {
        words.precomposedStringWithCanonicalMapping.lowercased()
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func patternKey(_ dots: [Int], salt: Data) throws -> SymmetricKey {
        guard (6...25).contains(dots.count), dots.allSatisfy({ (0..<25).contains($0) }),
              Set(dots).count == dots.count else { throw StoreError.invalidCredential }
        let bytes = [1, 5, UInt8(dots.count)] + dots.map(UInt8.init)
        return try derive(bytes, salt: salt, rounds: 600_000)
    }

    static func recoveryKey(_ words: String, salt: Data) throws -> SymmetricKey {
        guard words.utf8.count <= 512 else { throw StoreError.invalidCredential }
        let phrase = normalize(words)
        guard phrase.split(separator: " ").count == 9 else { throw StoreError.invalidCredential }
        return try derive(Array(phrase.utf8), salt: salt, rounds: 800_000)
    }

    private static func derive(_ input: [UInt8], salt: Data, rounds: UInt32) throws -> SymmetricKey {
        var key = Data(count: 32)
        defer { key.resetBytes(in: 0..<32) }
        let result = key.withUnsafeMutableBytes { output in
            input.withUnsafeBytes { password in
                salt.withUnsafeBytes { bytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        password.bindMemory(to: Int8.self).baseAddress, password.count,
                        bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), rounds,
                        output.bindMemory(to: UInt8.self).baseAddress, output.count
                    )
                }
            }
        }
        guard result == kCCSuccess else { throw StoreError.unavailable }
        return SymmetricKey(data: key)
    }

    // Version 1 fixes both KDF profiles. The context identifies the purpose and slot.
    private static func key(_ base: SymmetricKey, salt: Data, context: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: base, salt: salt, info: context, outputByteCount: 32)
    }

    static func seal(_ data: Data, using base: SymmetricKey, context: Data) throws -> Data {
        let salt = try random(32)
        let derived = key(base, salt: salt, context: context)
        let box = try AES.GCM.seal(data, using: derived, authenticating: context + salt)
        guard let combined = box.combined else { throw StoreError.unavailable }
        return salt + combined
    }

    static func open(_ data: Data, using base: SymmetricKey, context: Data) throws -> Data {
        guard data.count >= 60 else { throw StoreError.corrupt }
        let salt = data.prefix(32)
        let derived = key(base, salt: salt, context: context)
        let box = try AES.GCM.SealedBox(combined: data.dropFirst(32))
        return try AES.GCM.open(box, using: derived, authenticating: context + salt)
    }
}

struct InstallationSalt {
    let service: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrAccount as String: "installation-salt.v1",
         kSecAttrService as String: service,
         kSecAttrSynchronizable as String: false]
    }

    func read(allowEnrollment: Bool) throws -> Data {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        switch SecItemCopyMatching(request as CFDictionary, &item) {
        case errSecSuccess:
            guard let salt = item as? Data, salt.count == 32 else { throw StoreError.corrupt }
            return salt
        case errSecItemNotFound:
            guard allowEnrollment else { throw StoreError.missingSalt }
            let salt = try VaultCrypto.random(32)
            var entry = query
            entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            entry[kSecValueData as String] = salt
            guard SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else {
                throw StoreError.unavailable
            }
            return salt
        default:
            throw StoreError.unavailable
        }
    }
}
