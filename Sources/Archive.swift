// The window that picks old sessions to archive.
//
// Only Claude can archive a session, so the button opens a new chat with the
// list already typed in, and nothing happens until you send it.

import SwiftUI

final class ArchiveWindow {
    private var window: NSWindow?
    private var picked = Picked()

    func show(_ store: Store) {
        store.refreshDetails()
        picked = Picked()
        let view = ArchiveView(store: store, picked: picked) { [weak self] in self?.window?.close() }
        let w = window ?? NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.contentViewController = NSHostingController(rootView: view)
        w.title = "Archive Sessions"
        w.isReleasedWhenClosed = false
        if window == nil { w.center() }
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}

/// What you changed; the rest follows what looks done.
final class Picked: ObservableObject {
    @Published var changed: [String: Bool] = [:]
    func has(_ s: Session) -> Bool { changed[s.id] ?? s.looksDone }
}

struct ArchiveView: View {
    @ObservedObject var store: Store
    @ObservedObject var picked: Picked
    var close: () -> Void

    var body: some View {
        let all = store.archivable, chosen = all.filter(picked.has)
        let frees = chosen.reduce(0) { $0 + (store.use.memoryOf[$1.pid] ?? 0) }
        VStack(alignment: .leading, spacing: 0) {
            Text("You send the list in a new Claude chat. Git-ignored files in worktrees may be lost.")
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    group("Looks done", all.filter(\.looksDone))
                    group("Other idle sessions", all.filter { !$0.looksDone })
                }
                .padding(8)
            }
            .frame(height: 420)
            Divider()
            HStack {
                Text(chosen.isEmpty ? "Nothing selected" : "Frees about \(size(frees))").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button(chosen.count == 1 ? "Archive 1 Session in Claude" : "Archive \(chosen.count) Sessions in Claude") {
                    askClaude(toArchive: chosen)
                    close()
                }
                .keyboardShortcut(.defaultAction).disabled(chosen.isEmpty)
            }
            .padding(16)
        }
        .font(.system(size: 13))
        .frame(width: 520)
    }

    @ViewBuilder private func group(_ title: String, _ list: [Session]) -> some View {
        if !list.isEmpty {
            Header(title, list.count, clear: list.allSatisfy(picked.has) ? "Deselect All" : "Select All") {
                let on = !list.allSatisfy(picked.has)
                for s in list { picked.changed[s.id] = on }
            }
            // Newest first: those are the ones you may still want to keep.
            ForEach(list.sorted { $0.since > $1.since }) { s in
                Toggle(isOn: Binding(get: { picked.has(s) }, set: { picked.changed[s.id] = $0 })) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title).lineLimit(1)
                            Text(facts(s)).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 12)
                        Text(size(store.use.memoryOf[s.pid] ?? 0)).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .toggleStyle(.checkbox).padding(.horizontal, 8).padding(.vertical, 5)
            }
        }
    }
}

private func facts(_ s: Session) -> String {
    let used = Date().timeIntervalSince(s.since) < 60 ? "Used just now" : "Last used \(ago(s.since)) ago"
    let open = s.pulls.filter(\.isOpen), merged = s.pulls.filter { $0.isMerged && !$0.isOpen }.count
    let closed = s.pulls.count - open.count - merged
    func count(_ n: Int, _ state: String) -> String? { n == 0 ? nil : n == 1 ? "1 PR \(state)" : "\(n) PRs \(state)" }
    let pulls = [count(open.count, "open"), count(merged, "merged"), count(closed, "closed")].compactMap { $0 }
    return ([used] + (pulls.isEmpty ? ["No PRs"] : pulls)).joined(separator: " · ")
}

func archivePrompt(_ list: [Session]) -> String {
    """
    Archive these \(list.count) sessions. I picked them in Bottleneck, my menu bar app.

    Skip a session and tell me if it is working, waits for me, or has uncommitted changes in its worktree.

    \(list.map { "- \($0.title) (\($0.id))" }.joined(separator: "\n"))
    """
}

private func askClaude(toArchive list: [Session]) {
    var url = URLComponents(string: "claude://code/new")!
    url.queryItems = [URLQueryItem(name: "q", value: archivePrompt(list))]
    if let url = url.url { NSWorkspace.shared.open(url) }
}
