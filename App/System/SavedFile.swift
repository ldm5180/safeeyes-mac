// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Something to remember between runs, in a file beside the settings.
@MainActor struct SavedFile<Value: Codable> {
    let url: URL

    /// Nil if there is none, or it can't be read.
    func load() -> Value? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func save(_ value: Value) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
        } catch {
            log.error("Can't save \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    func delete() { try? FileManager.default.removeItem(at: url) }
}
