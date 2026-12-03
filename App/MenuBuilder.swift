import AppKit

/// MenuEntry 배열을 NSMenu로 만든다. 항목을 고르면 onSelect(id)를 부른다.
final class MenuBuilder: NSObject {
    static let maxEntries = 50
    static let maxDepth = 2

    private let onSelect: (String) -> Void

    init(onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
    }

    func menu(_ entries: [MenuEntry], depth: Int = 1) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries.prefix(Self.maxEntries) {
            menu.addItem(menuItem(for: entry, depth: depth))
        }
        return menu
    }

    private func menuItem(for entry: MenuEntry, depth: Int) -> NSMenuItem {
        if entry.isSeparator { return .separator() }
        if entry.isHeader { return .sectionHeader(title: entry.title) }

        let item = NSMenuItem(title: entry.title, action: #selector(select(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = entry.id
        item.isEnabled = entry.enabled
        item.state = entry.checked ? .on : .off
        item.image = entry.image
        if let key = entry.key {
            applyKey(key, to: item)
        }
        if !entry.submenu.isEmpty && depth < Self.maxDepth {
            item.action = nil
            item.submenu = menu(entry.submenu, depth: depth + 1)
        }
        return item
    }

    /// 호스트가 붙이는 항목(앱 숨기기, 접힌 아이템 등). 고르면 handler를 부른다.
    func action(_ title: String, _ handler: @escaping () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = handler
        return item
    }

    /// "⌘N" 같은 표시용 단축키를 NSMenuItem 형식으로 바꾼다.
    private func applyKey(_ key: String, to item: NSMenuItem) {
        let modifiers: [Character: NSEvent.ModifierFlags] = [
            "⌘": .command, "⌥": .option, "⇧": .shift, "⌃": .control,
        ]
        var mask: NSEvent.ModifierFlags = []
        var rest = ""
        for char in key {
            if let flag = modifiers[char] {
                mask.insert(flag)
            } else {
                rest.append(char)
            }
        }
        item.keyEquivalent = rest.lowercased()
        item.keyEquivalentModifierMask = mask
    }

    @objc private func run(_ sender: NSMenuItem) {
        (sender.representedObject as? () -> Void)?()
    }

    @objc private func select(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            onSelect(id)
        }
    }
}
