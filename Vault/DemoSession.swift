import Foundation
import Observation

@MainActor @Observable
final class SampleLibrary {
    var samples: [Int] = []
    var favorites: Set<Int> = []
    var folders: [String: [Int]] = [:]
    var hideFilenames = false
    var backupPreview = false

    func add(_ ids: [Int], to folder: String?) {
        for id in ids where (1...12).contains(id) && !samples.contains(id) {
            samples.append(id)
            if let folder, folders[folder] != nil {
                folders[folder]?.append(id)
            }
        }
    }
}

// shortcut: In-memory practice data only, replace with reviewed storage before accepting user files.
@MainActor @Observable
final class DemoSession {
    enum Route {
        case welcome, unlock, unknown([Int]), recover
        case draw, confirm([Int]), words, storage
        case library(SampleLibrary, isNew: Bool)
    }

    private struct Record {
        var pattern: [Int]
        let words: String
        let library: SampleLibrary
    }

    private var records: [Record] = []
    private var replacing: Int?
    private var pendingPattern: [Int] = []
    private(set) var words = ""
    private(set) var route: Route = .welcome
    var backupPreview = false
    // The shared entry pad has no vault identity until a pattern is submitted.
    var hideTrail = false
    var notice: String?

    func lock() {
        replacing = nil
        pendingPattern = []
        words = ""
        notice = nil
        backupPreview = false
        route = .unlock
    }

    func welcome() {
        lock()
        route = .welcome
    }

    func begin() {
        lock()
        route = .draw
    }

    func unlock(_ pattern: [Int]) {
        if let match = records.first(where: { $0.pattern == pattern }) {
            route = .library(match.library, isNew: false)
        } else {
            route = .unknown(pattern)
        }
    }

    func retryDrawing() { route = .draw }

    func propose(_ pattern: [Int]) {
        guard !records.contains(where: { $0.pattern == pattern }) else {
            notice = "Choose a different practice pattern."
            return
        }
        route = .confirm(pattern)
    }

    func confirm(_ pattern: [Int]) {
        guard case .confirm(let expected) = route, expected == pattern else { return }
        if let index = replacing {
            records[index].pattern = pattern
            replacing = nil
            route = .library(records[index].library, isNew: false)
        } else {
            pendingPattern = pattern
            regenerate()
            route = .words
        }
    }

    func regenerate() {
        let pool = "maple path bay paper mist hill field pine sky oak river lake meadow rain fern dawn rock sea"
        var candidate: String
        repeat {
            candidate = pool.split(separator: " ").shuffled().prefix(9).joined(separator: " ")
        } while candidate == words || records.contains(where: { $0.words == candidate })
        words = candidate
    }

    func reviewWords() { route = .words }
    func chooseStorage() { route = .storage }

    func finish() {
        guard case .storage = route, !pendingPattern.isEmpty, !words.isEmpty else { return }
        let library = SampleLibrary()
        library.backupPreview = backupPreview
        records.append(Record(pattern: pendingPattern, words: words, library: library))
        lock()
        route = .library(library, isNew: true)
    }

    func showRecovery() {
        lock()
        route = .recover
    }

    func recover(_ phrase: String) {
        let normalized = phrase.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let index = records.firstIndex(where: { $0.words == normalized }) else {
            notice = "These words don’t match a practice vault in this session."
            return
        }
        replacing = index
        route = .draw
    }

    func cancelDrawing() {
        if replacing != nil || !records.isEmpty { lock() } else { welcome() }
    }
}
