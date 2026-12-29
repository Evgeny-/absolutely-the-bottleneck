// The settings window and the values behind it.

import ServiceManagement
import SwiftUI

/// How the menu bar item says that sessions wait or have finished.
enum Look: String, CaseIterable {
    case dots, squares, eyes
    var title: String {
        switch self {
        case .dots: return "Dots and numbers"
        case .squares: return "Colored squares"
        case .eyes: return "Colored eyes only"
        }
    }
}

enum Prefs {
    private static let d = UserDefaults.standard

    static func register() {
        d.register(defaults: [
            "banners": true, "bannersAbout": "all", "sound": "Default", "quietInClaude": true,
            "nameSeconds": 3.0, "namesInClaude": true, "look": Look.squares.rawValue, "warnAt": 90.0,
        ])
    }

    static var banners: Bool { d.bool(forKey: "banners") }
    static var onlyWaiting: Bool { d.string(forKey: "bannersAbout") == "waiting" }
    /// "None", "Default" or the name of a macOS alert sound.
    static var sound: String { d.string(forKey: "sound") ?? "Default" }
    /// Percent of a plan limit, 0 for never.
    static var warnAt: Double { d.double(forKey: "warnAt") }
    static var quietInClaude: Bool { d.bool(forKey: "quietInClaude") }
    static var nameSeconds: Double { d.double(forKey: "nameSeconds") }
    static var namesInClaude: Bool { d.bool(forKey: "namesInClaude") }
    static var look: Look { Look(rawValue: d.string(forKey: "look") ?? "") ?? .squares }

    static let sounds = ((try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? [])
        .filter { $0.hasSuffix(".aiff") }.map { String($0.dropLast(5)) }.sorted()
}

struct SettingsView: View {
    @ObservedObject var banners: Banners
    @ObservedObject private var login = LoginItem.shared
    @ObservedObject private var hotkey = Hotkey.shared
    @AppStorage("banners") private var isOn = true
    @AppStorage("bannersAbout") private var about = "all"
    @AppStorage("sound") private var sound = "Default"
    @AppStorage("warnAt") private var warnAt = 90.0
    @AppStorage("quietInClaude") private var quietInClaude = true
    @AppStorage("nameSeconds") private var nameSeconds = 3.0
    @AppStorage("namesInClaude") private var namesInClaude = true
    @AppStorage("look") private var look = Look.squares

    var body: some View {
        Form {
            Section("Notifications") {
                Toggle("Show notifications", isOn: $isOn)
                if isOn, banners.isAllowed == false {
                    LabeledContent("macOS blocks them for this app") {
                        Button("Open System Settings") { banners.openSystemSettings() }
                    }
                }
                Group {
                    Picker("When Claude", selection: $about) {
                        Text("finishes or waits for me").tag("all")
                        Text("waits for me").tag("waiting")
                    }
                    Picker("Warn about plan limits", selection: $warnAt) {
                        Text("Never").tag(0.0)
                        ForEach([50.0, 75, 80, 90, 95], id: \.self) { Text("At \(Int($0))% used").tag($0) }
                    }
                    Picker("Sound", selection: $sound) {
                        Text("None").tag("None")
                        Text("Default").tag("Default")
                        Divider()
                        ForEach(Prefs.sounds, id: \.self) { Text($0).tag($0) }
                    }
                    Toggle("Stay quiet while I'm in Claude", isOn: $quietInClaude)
                }
                .disabled(!isOn)
            }
            Section("Menu bar") {
                Picker("Icon", selection: $look) {
                    ForEach(Look.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Show the session's name", selection: $nameSeconds) {
                    Text("Never").tag(0.0)
                    Text("For 1 second").tag(1.0)
                    Text("For 3 seconds").tag(3.0)
                    Text("For 5 seconds").tag(5.0)
                }
                Toggle("Also while I'm in Claude", isOn: $namesInClaude).disabled(nameSeconds == 0)
            }
            Section {
                LabeledContent("Open the next session that needs me") { HotkeyField(hotkey: hotkey) }
            } header: {
                Text("Keyboard shortcut")
            } footer: {
                if hotkey.isTaken { Text("Another app already uses this shortcut.") }
            }
            Section {
                Toggle("Open this app when I log in", isOn: Binding(get: { login.isOn }, set: { login.isOn = $0 }))
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
        .onChange(of: isOn) { _, on in if on { banners.ask() } }
        .onChange(of: sound) { _, name in
            if name == "Default" { NSSound.beep() } else { NSSound(named: name)?.play() }
        }
    }
}

final class LoginItem: ObservableObject {
    static let shared = LoginItem()
    /// For the check's pictures.
    var looks: Bool?
    var isOn: Bool {
        get { looks ?? (SMAppService.mainApp.status == .enabled) }
        set {
            objectWillChange.send()
            try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            // If you turned it off in System Settings before, only you can turn it on again.
            if newValue, !isOn { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}
