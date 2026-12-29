// A keyboard shortcut that works in every app, also a bare key such as F6.

import AppKit
import Carbon.HIToolbox
import SwiftUI

final class Hotkey: ObservableObject {
    static let shared = Hotkey()
    var onPress: () -> Void = {}
    @Published private(set) var isTaken = false
    @Published private(set) var isRecording = false
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var monitor: Any?

    private var saved: [String: Any]? { UserDefaults.standard.dictionary(forKey: "shortcut") }
    var name: String? { saved?["name"] as? String }

    private init() {
        // Closing the window or leaving it is a no.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.isRecording == true { self?.stop() }
        }
    }

    func register() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        isTaken = false
        guard let saved, let code = saved["code"] as? Int, let modifiers = saved["modifiers"] as? Int else { return }
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in Hotkey.shared.onPress(); return noErr }, 1, &type, nil, &handler)
        }
        let id = EventHotKeyID(signature: 0x434D_4231, id: 1)
        isTaken = RegisterEventHotKey(UInt32(code), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &ref) != noErr
    }

    func record() {
        guard !isRecording else { return stop() }
        isRecording = true
        // Let go of the current one, or macOS keeps that key from the window.
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] in
            self?.take($0)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        register()
    }

    func clear() {
        UserDefaults.standard.removeObject(forKey: "shortcut")
        objectWillChange.send()
        register()
    }

    func take(_ e: NSEvent) {
        let flags = e.modifierFlags.intersection([.control, .option, .shift, .command])
        let code = Int(e.keyCode)
        if code == kVK_Escape, flags.isEmpty { return stop() }
        // A bare letter would never reach the app you type in; F1 to F20 are free to take.
        let isFunctionKey = Self.keys[code]?.hasPrefix("F") == true
        guard isFunctionKey || !flags.subtracting(.shift).isEmpty else { return NSSound.beep() }
        let signs: [(NSEvent.ModifierFlags, String, Int)] = [
            (.control, "⌃", controlKey), (.option, "⌥", optionKey), (.shift, "⇧", shiftKey), (.command, "⌘", cmdKey),
        ]
        let held = signs.filter { flags.contains($0.0) }
        let key = Self.keys[code] ?? e.charactersIgnoringModifiers?.uppercased() ?? "?"
        UserDefaults.standard.set(
            ["code": code, "modifiers": held.reduce(0) { $0 | $1.2 }, "name": held.map(\.1).joined() + key], forKey: "shortcut")
        stop()
    }

    private static let keys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
    ]
}

struct HotkeyField: View {
    @ObservedObject var hotkey: Hotkey
    var body: some View {
        HStack(spacing: 6) {
            Button(hotkey.isRecording ? "Press a key…" : hotkey.name ?? "Choose…") { hotkey.record() }
            if hotkey.name != nil, !hotkey.isRecording {
                Button(action: hotkey.clear) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless).foregroundStyle(.secondary)
                    .help("Remove the shortcut").accessibilityLabel("Remove the shortcut")
            }
        }
    }
}
