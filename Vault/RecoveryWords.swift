import Foundation

enum RecoveryWords {
    static func generate() throws -> String {
        guard let url = Bundle.main.url(forResource: "eff-long-v1", withExtension: "txt")
        else { throw StoreError.unavailable }
        let words = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        guard words.count == 7776, Set(words).count == words.count else { throw StoreError.corrupt }
        // Reject the incomplete last interval. Each draw is independent, including repeats.
        let limit = (65536 / words.count) * words.count
        var phrase: [Substring] = []
        while phrase.count < 9 {
            let value = try VaultCrypto.random(2).reduce(0) { $0 * 256 + Int($1) }
            if value < limit { phrase.append(words[value % words.count]) }
        }
        return phrase.joined(separator: " ")
    }

    static func validLength(_ phrase: String) -> Bool {
        phrase.utf8.count <= 512 && phrase.split(whereSeparator: \.isWhitespace).count == 9
    }
}

// A local UI delay, separate from credential verification. No per-vault identifiers or input.
struct RecoveryDelay {
    let defaults: UserDefaults
    private let counter = "recovery.failures"
    private let deadline = "recovery.deadline"

    func remaining(at now: Date = Date()) -> Int {
        let delta = defaults.double(forKey: deadline) - now.timeIntervalSince1970
        return Int(min(300, max(0, ceil(delta))))
    }

    func failed(at now: Date = Date()) {
        let failures = min(8, max(0, defaults.integer(forKey: counter)) + 1)
        defaults.set(failures, forKey: counter)
        if failures >= 3 {
            let seconds = min(300, 10 << (failures - 3))
            defaults.set(now.addingTimeInterval(TimeInterval(seconds)).timeIntervalSince1970, forKey: deadline)
        }
    }

    func reset() {
        defaults.removeObject(forKey: counter)
        defaults.removeObject(forKey: deadline)
    }
}
