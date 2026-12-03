import AppKit

/// click 메시지의 modifiers 값 (PROTOCOL.md 7.2)
enum ClickModifiers {
    private static let names: [(NSEvent.ModifierFlags, String)] = [
        (.command, "command"), (.option, "option"), (.shift, "shift"), (.control, "control"),
    ]

    static func names(of flags: NSEvent.ModifierFlags) -> [String] {
        names.filter { flags.contains($0.0) }.map(\.1)
    }
}
