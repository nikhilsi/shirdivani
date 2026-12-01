import Network
import SwiftUI

/// Settings, Downloads (spec 4.2; step 7): keep a voice's whole book on the phone for listening without the
/// internet. Each voice downloads in one go, in the background and over Wi-Fi, after a check that the phone has
/// room. A voice's book includes the recordings that play for the chapters it lacks, so every chapter plays.
/// Chapters that have played are already on the phone and count. Copied from AmritBani's DownloadsView.
struct DownloadsView: View {
    let dataService: DataService
    let downloads: DownloadStore
    let theme: AppTheme

    @State private var shortOfSpace: String?
    @State private var removing: Group?
    /// "iPhone" or "iPad", so the words fit the device (AmritBani breaker finding 12).
    private var device: String { UIDevice.current.model }
    /// Built once when the screen opens.
    @State private var groups: [Group] = []
    @State private var free: Int64 = 0
    @State private var freeCheckedAt = Date.distantPast
    /// On cellular or a hotspot, queued downloads wait for Wi-Fi (AmritBani downloads review, finding 7).
    @State private var onWiFi = true
    @State private var monitor: NWPathMonitor?

    fileprivate struct Group: Identifiable {
        let id: String
        let name: String
        /// Which chapters play in another voice, for example "Chapters 6, 8 and 20 play in Avani Pandya's voice."
        let fillIns: [String]
        let files: [AudioFile]
        var total: Int { files.reduce(0) { $0 + $1.bytes } }
    }

    /// One row per voice, in the picker's order.
    private var voiceGroups: [Group] {
        guard let catalog = dataService.voices, let order = dataService.index?.chapters.map(\.key) else { return [] }
        return catalog.voices.map { v in
            Group(id: v.id, name: v.name,
                  fillIns: catalog.fillIns(for: v, order: order).map { PlaybackLogic.fillInLine(keys: $0.keys, voiceName: $0.voice.name) },
                  files: catalog.wholeBook(for: v, order: order))
        }
    }

    var body: some View {
        List {
            Section {
                ForEach(groups) { row($0) }
            } header: {
                Text("Voices")
            } footer: {
                Text(String(localized: "Downloads wait for Wi-Fi. They keep going when the \(device) is locked. A chapter that has played is already on this \(device). Free space on this \(device): \(size(free))."))
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .alert("Not enough space", isPresented: Binding(get: { shortOfSpace != nil }, set: { if !$0 { shortOfSpace = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(shortOfSpace ?? "")
        }
        .confirmationDialog(removing.map { String(localized: "Remove \($0.name)'s book from this \(device)?") } ?? "",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let removing { downloads.removeAll(removing.files) }
            }
        } message: {
            Text("It will play from the internet again. You can download it here again.")
        }
        .task {
            groups = voiceGroups
            free = DownloadStore.freeBytes
            downloads.refreshQueued()
            let m = NWPathMonitor()
            m.pathUpdateHandler = { path in
                let wifi = path.status == .satisfied && !path.isExpensive
                DispatchQueue.main.async { onWiFi = wifi }
            }
            m.start(queue: .main)
            monitor = m
            #if DEBUG
            // Test aid: launch with "-SVDownload <voice id>" to start that voice's download, and "-SVStopAfter
            // <seconds>" to stop it that long after, for the simulator, which can't tap.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-SVDownload"), i + 1 < args.count, let g = groups.first(where: { $0.id == args[i + 1] }) {
                start(g, stored: downloads.bytesStored(g.files))
                if let j = args.firstIndex(of: "-SVStopAfter"), j + 1 < args.count, let secs = Double(args[j + 1]) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + secs) { downloads.stopAll(g.files) }
                }
            }
            #endif
        }
        .onDisappear { monitor?.cancel() }
        .onChange(of: downloads.changes) { _, _ in
            // Free space, at most every few seconds while files land.
            guard Date().timeIntervalSince(freeCheckedAt) > 5 else { return }
            free = DownloadStore.freeBytes
            freeCheckedAt = Date()
        }
    }

    private func row(_ g: Group) -> some View {
        _ = downloads.changes                       // refresh as files land
        let stored = downloads.bytesStored(g.files)
        let waiting = g.files.contains { downloads.queued.contains($0.file) }
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: g.name)
                    .font(.headline)
                    .foregroundStyle(theme.primaryTextColor)
                Text(String(localized: "The whole book · \(size(Int64(g.total)))"))
                    .font(.caption)
                    .foregroundStyle(theme.secondaryTextColor)
                ForEach(g.fillIns, id: \.self) { line in
                    Text(verbatim: line)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                }
                if waiting && !onWiFi {
                    Text(String(localized: "Waiting for Wi-Fi: \(size(Int64(stored))) of \(size(Int64(g.total)))"))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                } else if waiting {
                    Text(String(localized: "Downloading: \(size(Int64(stored))) of \(size(Int64(g.total)))"))
                        .font(.caption)
                        .foregroundStyle(theme.accentColor)
                } else if stored == g.total {
                    Text("On this \(device)")
                        .font(.caption)
                        .foregroundStyle(theme.accentColor)
                } else if stored > 0 {
                    Text(String(localized: "\(size(Int64(stored))) of \(size(Int64(g.total))) on this \(device)"))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                }
            }
            Spacer(minLength: 8)
            if waiting {
                Button("Stop") { downloads.stopAll(g.files) }
                    .buttonStyle(.borderless)
            } else {
                if stored < g.total {
                    Button("Download") { start(g, stored: stored) }
                        .buttonStyle(.borderless)
                }
                if stored > 0 {
                    Button("Remove") { removing = g }
                        .buttonStyle(.borderless)
                        .foregroundStyle(theme.secondaryTextColor)
                }
            }
        }
        .font(.subheadline.weight(.medium))
        .tint(theme.accentColor)
        .listRowBackground(theme.cardBackgroundColor)
    }

    /// The free-space check, then the download. Counts what's already queued, and leaves 300 MB spare for the
    /// phone (AmritBani downloads review, finding 8).
    private func start(_ g: Group, stored: Int) {
        guard let catalog = dataService.voices else { return }
        let needed = Int64(g.total - stored)
        let room = DownloadStore.freeBytes - Int64(downloads.queuedBytes) - 300_000_000
        guard room >= needed else {
            shortOfSpace = String(localized: "\(g.name)'s book needs \(size(needed)). There's room for \(size(max(0, room))). That counts what's already downloading. It also leaves 300 MB free for the \(device).")
            return
        }
        downloads.downloadAll(g.files, baseURL: catalog.baseUrl)
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
