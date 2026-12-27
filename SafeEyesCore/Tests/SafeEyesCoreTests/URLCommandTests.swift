// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SafeEyesCore

@Test func linksAskForWhatTheMenuCanDo() throws {
    let expected: [(String, MenuAction)] = [
        ("safeeyesmac://take-break", .takeBreak(nil)), ("safeeyesmac://take-break?type=short", .takeBreak(.short)),
        ("safeeyesmac://take-break?type=long", .takeBreak(.long)), ("SafeEyesMac://Enable", .enable),
        ("safeeyesmac://disable", .disable(seconds: nil)), ("safeeyesmac://disable?minutes=30", .disable(seconds: 1800)),
        ("safeeyesmac://settings", .settings),
    ]
    for (link, action) in expected { #expect(MenuAction(url: try #require(URL(string: link))) == action, "\(link)") }
}

@Test(arguments: [
    "safeeyesmac://", "safeeyesmac://quit", "safeeyesmac://fly", "https://take-break", "safeeyesmac://take-break?type=huge",
    "safeeyesmac://disable?minutes=0", "safeeyesmac://disable?minutes=-5", "safeeyesmac://disable?minutes=soon",
    "safeeyesmac://disable?minutes=999999999999999999999", "safeeyesmac://disable?minutes=1441", "safeeyesmac://disable/now",
]) func otherLinksDoNothing(link: String) throws {
    #expect(MenuAction(url: try #require(URL(string: link))) == nil)
}
