import AppKit
import Carbon.HIToolbox

struct HotKeyCombo: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32      // Carbon flags
    var label: String
    static let standard = HotKeyCombo(keyCode: UInt32(kVK_ANSI_C), modifiers: UInt32(controlKey | optionKey), label: "⌃⌥C")

    init(keyCode: UInt32, modifiers: UInt32, label: String) { self.keyCode = keyCode; self.modifiers = modifiers; self.label = label }

    /// Nil unless the keys include ⌘, ⌥ or ⌃, so a plain letter can't be taken from every app.
    init?(event: NSEvent) {
        let f = event.modifierFlags
        guard !f.intersection([.command, .option, .control]).isEmpty else { return nil }
        var mods = 0, text = ""
        if f.contains(.control) { mods |= controlKey; text += "⌃" }
        if f.contains(.option) { mods |= optionKey; text += "⌥" }
        if f.contains(.shift) { mods |= shiftKey; text += "⇧" }
        if f.contains(.command) { mods |= cmdKey; text += "⌘" }
        let names = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        let key = names[Int(event.keyCode)] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(mods), label: text + key)
    }
}

/// One system-wide shortcut through Carbon, which needs no Accessibility permission.
@MainActor final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            let me = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { me.action() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Returns false when another app already owns the shortcut.
    @discardableResult func set(_ combo: HotKeyCombo?) -> Bool {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        guard let combo else { return true }
        let id = EventHotKeyID(signature: 0x434C_4E42, id: 1)
        return RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr
    }
}
