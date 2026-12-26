// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public extension Config {
    /// The bundled settings with the user's own on top. `problems` says, for the user, what was ignored.
    static func load(defaults: Data, user: Data?) -> (config: Config, problems: [String]) {
        var config = Config()
        // The bundled file is tested, so a failure here just leaves the built-in values.
        _ = try? config.apply(json: defaults)
        guard let user else { return (config, []) }
        do {
            let ignored = try config.apply(json: user)
            return (config, ignored.sorted().map { "Ignored \($0)." })
        } catch {
            return (config, ["The file is not valid JSON, so the default settings are in use."])
        }
    }
}
