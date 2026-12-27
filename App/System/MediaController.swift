// Follows StandLock's MediaController.swift (https://github.com/yagizdo/standlock), MIT License.
// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Pauses whatever plays music or video. macOS has no public way to do this, so it may stop working in a later version.
@MainActor enum MediaController {
    /// Nil if this version of macOS doesn't have it.
    static let pause: (() -> Void)? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
              let symbol = dlsym(library, "MRMediaRemoteSendCommand")
        else { return nil }
        typealias SendCommand = @convention(c) (UInt32, AnyObject?) -> Bool
        let send = unsafeBitCast(symbol, to: SendCommand.self)
        // 1 is pause, not play/pause, so it can't start anything.
        return { _ = send(1, nil) }
    }()
}
