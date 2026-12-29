// The panel under the icon: sessions on the left, limits and memory on the right.

import SwiftUI

struct Panel: View {
    @ObservedObject var store: Store
    @ObservedObject var banners: Banners
    var open: (Session) -> Void
    var openArchive: () -> Void
    var openSettings: () -> Void
    @ObservedObject private var login = LoginItem.shared
    @AppStorage("banners") private var wantsBanners = true
    @StateObject private var all = Flag()
    @StateObject var servers = Flag()
    private let shown = 6

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                fitted(left).frame(width: 340)
                Divider()
                fitted(right).frame(width: 260)
            }
            .frame(maxHeight: store.maxHeight - 70)
            Divider()
            HStack {
                // One offer at a time, and none for what you turned off in Settings.
                if wantsBanners, banners.isAllowed != true {
                    offer("Get a notification when Claude needs you") { banners.turnOn() }
                } else if !login.isOn {
                    offer("Open this app when you log in") { login.isOn = true }
                }
                Spacer()
                Button(action: openSettings) { Label("Settings", systemImage: "gearshape") }
                    .buttonStyle(.borderless)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .font(.system(size: 13))
        .fixedSize()
    }

    @ViewBuilder private func offer(_ text: String, turnOn: @escaping () -> Void) -> some View {
        Text(text).foregroundStyle(.secondary)
        Button("Turn On", action: turnOn).controlSize(.small)
    }

    /// Scrolls once it would be taller than the screen.
    private func fitted(_ column: some View) -> some View {
        ViewThatFits(in: .vertical) {
            column
            ScrollView { column }
        }
    }

    private var left: some View {
        let waiting = store.kind(.waiting), finished = store.kind(.finished)
        let working = store.kind(.working), decisions = store.kind(.decision)
        return VStack(alignment: .leading, spacing: 0) {
            if waiting.isEmpty && finished.isEmpty && working.isEmpty && decisions.isEmpty {
                Text("Nothing new").foregroundStyle(.secondary).padding(8)
            }
            if !waiting.isEmpty {
                Header("Waiting for you", waiting.count)
                ForEach(waiting) { row($0, .waiting) }
            }
            if !finished.isEmpty {
                Header("Finished", finished.count, clear: "Mark All as Read") { store.markAsRead(finished) }
                ForEach(all.on ? finished : Array(finished.prefix(shown))) { row($0, .finished) }
                if finished.count > shown {
                    Row(action: { all.on.toggle() }) {
                        Text(all.on ? "Show less" : "\(finished.count - shown) more").foregroundStyle(.secondary)
                            .padding(.leading, 16)
                        Spacer()
                    }
                }
            }
            if !working.isEmpty {
                Header("Working", working.count)
                ForEach(working) { row($0, .working) }
            }
            if !decisions.isEmpty {
                Header("Needs your decision", decisions.count, clear: "Hide All") { store.markAsRead(decisions) }
                ForEach(decisions) { row($0, .decision) }
            }
        }
        .padding(8)
    }

    private func row(_ s: Session, _ kind: Kind) -> some View {
        let dismiss = kind == .finished ? "Mark as Read" : kind == .decision ? "Hide until Claude replies again" : nil
        return Row(action: { open(s) }, trailing: ago(s.since), dismiss: dismiss, onDismiss: { store.markAsRead([s]) }) {
            Dot(kind: kind)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.title).lineLimit(1)
                if !s.detail.isEmpty {
                    Text(s.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                        .lineLimit(kind == .waiting ? 4 : 2).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
        }
        .help(s.detail.isEmpty ? s.title : s.detail)
    }

    private var right: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(store.limits) { LimitView(limit: $0) }
            memory
        }
        .padding(16)
    }

    private var memory: some View {
        let u = store.use
        let ram = ProcessInfo.processInfo.physicalMemory
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(size(u.total)).font(.system(size: 22, weight: .semibold)).monospacedDigit()
                Text("of \(ram / 1_073_741_824) GB memory").foregroundStyle(.secondary)
            }
            GeometryReader { g in
                HStack(spacing: 2) {
                    let w = g.size.width / CGFloat(ram)
                    Rectangle().fill(shade(0)).frame(width: CGFloat(u.sessions) * w)
                    Rectangle().fill(shade(1)).frame(width: CGFloat(u.app) * w)
                    Rectangle().fill(shade(2)).frame(width: CGFloat(u.serverMemory) * w)
                    Spacer(minLength: 0)
                }
                .background(.quaternary)
                .clipShape(Capsule())
            }
            .frame(height: 6)
            Line("\(u.sessionCount) sessions", size(u.sessions), shade(0))
            Line("Claude app", size(u.app), shade(1))
            if !u.servers.isEmpty {
                Button { servers.on.toggle() } label: {
                    Line("\(u.servers.count) local servers", size(u.serverMemory), shade(2), isOpen: servers.on)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if servers.on {
                    ForEach(u.servers) { g in ServerRow(group: g) { store.stop(g) } }
                }
            }
            let done = store.archivable.filter(\.looksDone).count
            if done > 0 {
                HStack {
                    Text(done == 1 ? "1 session looks done" : "\(done) sessions look done").foregroundStyle(.secondary)
                    Spacer()
                    Button("Archive…", action: openArchive).controlSize(.small)
                }
                .padding(.top, 4)
            }
        }
    }
}

/// One hue for the whole side, so orange and red stand out when a limit runs low.
private func shade(_ i: Int) -> Color { .indigo.opacity([1, 0.65, 0.4][i]) }

/// Stands in for @State, whose macro needs Xcode; this builds without it.
final class Flag: ObservableObject { @Published var on = false }

struct Header: View {
    let title: String
    let count: Int
    var clear: String?
    var onClear: () -> Void = {}
    init(_ title: String, _ count: Int, clear: String? = nil, onClear: @escaping () -> Void = {}) {
        (self.title, self.count, self.clear, self.onClear) = (title, count, clear, onClear)
    }
    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Text("\(count)").monospacedDigit().foregroundStyle(.tertiary)
            Spacer()
            if let clear, count > 1 { Button(clear, action: onClear).buttonStyle(.borderless).fontWeight(.regular) }
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 8).padding(.top, 9).padding(.bottom, 3)
    }
}

struct Line: View {
    let title, value: String
    let swatch: Color
    let isOpen: Bool?
    init(_ title: String, _ value: String, _ swatch: Color, isOpen: Bool? = nil) {
        (self.title, self.value, self.swatch, self.isOpen) = (title, value, swatch, isOpen)
    }
    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(swatch).frame(width: 8, height: 8)
            Text(title)
            if let isOpen {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            Spacer(minLength: 8)
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

struct LimitView: View {
    let limit: Limit
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(limit.title)
                Spacer()
                Text("\(Int(limit.used.rounded()))% used").monospacedDigit()
            }
            GeometryReader { g in
                Capsule().fill(.quaternary)
                Capsule().fill(limit.used < 75 ? shade(0) : limit.used < 90 ? .orange : .red)
                    .frame(width: g.size.width * min(1, limit.used / 100))
            }
            .frame(height: 6)
            if let resets = limit.resetText { Text(resets).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
    }
}

struct Dot: View {
    let kind: Kind
    var body: some View {
        Group {
            switch kind {
            case .waiting: Circle().fill(.orange)
            case .finished: Circle().fill(.blue)
            case .decision: Circle().strokeBorder(.orange, lineWidth: 1.5)
            default: Circle().strokeBorder(.secondary, lineWidth: 1.5)
            }
        }
        .frame(width: 8, height: 8).padding(.top, 4)
    }
}

struct Row<Content: View>: View {
    let action: () -> Void
    var trailing = ""
    var dismiss: String?
    var onDismiss: () -> Void = {}
    @StateObject var hover = Flag()
    @ViewBuilder let content: Content
    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                content
                Text(trailing).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
                    .opacity(hover.on && dismiss != nil ? 0 : 1)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if hover.on, let dismiss {
                Button(action: onDismiss) { Image(systemName: "checkmark.circle").frame(width: 24, height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.borderless).help(dismiss).accessibilityLabel(dismiss)
                    .padding(.trailing, 3).padding(.top, 1)
            }
        }
        .contextMenu { if let dismiss { Button(dismiss, action: onDismiss) } }
        .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(hover.on ? 1 : 0)))
        .onHover { hover.on = $0 }
    }
}

struct ServerRow: View {
    let group: ServerGroup
    let stop: () -> Void
    var body: some View {
        HStack(spacing: 6) {
            Text(group.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(size(group.memory)).foregroundStyle(.secondary).monospacedDigit().fixedSize()
            Button(action: stop) { Image(systemName: "stop.circle") }
                .buttonStyle(.borderless).help("Stop \(group.name)")
        }
        .padding(.leading, 14)
        .help(([(group.folder as NSString).abbreviatingWithTildeInPath] + group.ports.map { ":\($0)" }).joined(separator: "\n"))
    }
}
