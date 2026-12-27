// SPDX-License-Identifier: GPL-3.0-or-later
import SafeEyesCore
import SwiftUI

@MainActor @Observable final class BreakViewState {
    var model: BreakScreenModel
    let image: NSImage?

    init(_ model: BreakScreenModel) {
        self.model = model
        image = model.image.flatMap { NSImage(contentsOfFile: ($0 as NSString).expandingTildeInPath) }
        if let path = model.image, image == nil { log.error("Can't load the image \(path)") }
    }
}

struct BreakView: View {
    let state: BreakViewState
    let onAction: (BreakScreenAction) -> Void

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 30) {
                if let image = state.image {
                    let size = BreakScreenModel.imageSize(image.size, on: screen.size)
                    Image(nsImage: image).resizable().frame(width: size.width, height: size.height)
                }
                Text(state.model.message).font(.system(size: 32)).multilineTextAlignment(.center)
                Text(state.model.countdown).font(.system(size: 64, weight: .light).monospacedDigit())
                ForEach(state.model.notes, id: \.self) { Text($0).font(.system(size: 18)).foregroundStyle(.gray) }
                HStack(spacing: 16) {
                    if state.model.showsPostpone { button("Postpone", key: "Space", .postpone) }
                    if state.model.showsSkip { button("Skip", key: "Esc", .skip) }
                }
                if state.model.canPauseMedia {
                    Button("Pause Media", systemImage: "pause.fill") { onAction(.pauseMedia) }
                        .buttonStyle(.plain).foregroundStyle(.gray)
                }
            }
            .padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .background(.black)
        .ignoresSafeArea()
    }

    private func button(_ title: String, key: String, _ action: BreakScreenAction) -> some View {
        let works = state.model.buttonsWork
        return Button { onAction(action) } label: {
            Text(title).padding(.horizontal, 25).padding(.vertical, 10)
                .overlay(Capsule().stroke(lineWidth: 2))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(works ? .white : .gray)
        .disabled(!works)
        .help(key)
    }
}
