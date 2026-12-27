// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import SafeEyesCore

/// What to remember between runs, beside the settings.
@MainActor struct SessionFile {
    let url: URL

    /// Nil if there is none, or it can't be read.
    func load() -> Session? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    func save(_ session: Session) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(session).write(to: url, options: .atomic)
        } catch {
            log.error("Can't save the session: \(error.localizedDescription, privacy: .public)")
        }
    }

    func delete() { try? FileManager.default.removeItem(at: url) }
}
