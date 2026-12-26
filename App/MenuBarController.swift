// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SafeEyesCore

/// Draws the `MenuModel` in the menu bar.
@MainActor final class MenuBarController: NSObject, NSMenuDelegate {
    var model: () -> MenuModel = { MenuModel(MenuStatus()) { _ in "" } }
    var onAction: (MenuAction) -> Void = { _ in }
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()

    override init() {
        super.init()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        item.button?.imagePosition = .imageLeading
    }

    /// Also works while the menu is open.
    func refresh() {
        let model = model()
        let isOn = !model.allows(.enable)
        item.button?.image = NSImage(systemSymbolName: isOn ? "eye" : "eye.slash", accessibilityDescription: isOn ? "Safe Eyes" : "Safe Eyes, disabled")
        item.button?.title = model.title
        fill(menu, with: model.items)
    }

    func menuNeedsUpdate(_ menu: NSMenu) { if menu === self.menu { refresh() } }

    func popUp() {
        refresh()
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    func closeMenu() { menu.cancelTrackingWithoutAnimation() }

    private func fill(_ menu: NSMenu, with items: [MenuItem]) {
        // Change items in place, so that an open menu or submenu stays usable.
        while menu.numberOfItems > items.count { menu.removeItem(at: menu.numberOfItems - 1) }
        for (index, model) in items.enumerated() {
            if index < menu.numberOfItems, menu.items[index].isSeparatorItem != model.isSeparator { menu.removeItem(at: index) }
            if index >= menu.numberOfItems || menu.items[index].isSeparatorItem != model.isSeparator {
                menu.insertItem(model.isSeparator ? .separator() : NSMenuItem(), at: index)
            }
            if !model.isSeparator { update(menu.items[index], from: model) }
        }
    }

    private func update(_ item: NSMenuItem, from model: MenuItem) {
        item.title = model.title
        item.isEnabled = model.isEnabled
        item.state = model.isChecked ? .on : .off
        item.representedObject = model.action
        item.target = self
        item.action = model.action == nil ? nil : #selector(choose)
        if model.children.isEmpty {
            item.submenu = nil
        } else {
            let submenu = item.submenu ?? NSMenu()
            submenu.autoenablesItems = false
            fill(submenu, with: model.children)
            if item.submenu == nil { item.submenu = submenu }
        }
    }

    @objc private func choose(_ sender: NSMenuItem) {
        if let action = sender.representedObject as? MenuAction { onAction(action) }
    }
}
