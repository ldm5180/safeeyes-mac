// SPDX-License-Identifier: GPL-3.0-or-later

/// Offers to pause music and videos during a break. The original only does so while something plays,
/// but macOS doesn't tell other apps that any more.
@MainActor public final class MediaControl: Feature {
    public let id = "mediacontrol"
    public let isEnabled: Bool

    public init(_ config: FeatureConfig) { isEnabled = config.enabled }

    public func prepare(_ screen: inout BreakScreenModel) { screen.canPauseMedia = true }
}
