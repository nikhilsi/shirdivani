import Network
import SwiftUI

/// Settings, Downloads (spec 4.2; step 7): keep a voice's whole book on the phone for listening without the
/// internet. Each voice downloads in one go, in the background and over Wi-Fi, after a check that the phone has
/// room. A voice's book includes the recordings that play for the chapters it lacks, so every chapter plays.
/// Chapters that have played are already on the phone and count. Copied from AmritBani's DownloadsView.
///
/// Two voices' books can share files (the Sai Anand Foundation's has Avani Pandya's VI, VIII and XX). A row says
/// Downloading only for the voice that asked, Stop cancels only what no other voice still needs, and Remove deletes
/// only what no other voice's book needs while that book is on the phone or downloading (voices review, finding 1).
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
    @Environment(\.dynamicTypeSize) private var typeSize

    fileprivate struct Group: Identifiable {
        let id: String
        let name: String
        /// The voice in a sentence: "Avani Pandya's reading", "the Sai Anand Foundation's reading".
        let reading: String
        /// Which chapters play in another voice, for example "Chapters VI, VIII and XX play in Avani Pandya's reading."
        let fillIns: [String]
        let files: [AudioFile]
        var total: Int { files.reduce(0) { $0 + $1.bytes } }
    }

    /// One row per voice, in the picker's order.
    private var voiceGroups: [Group] {
        guard let catalog = dataService.voices, let order = dataService.index?.chapters.map(\.key) else { return [] }
        return catalog.voices.map { v in
            Group(id: v.id, name: v.name, reading: v.readingName,
                  fillIns: catalog.fillIns(for: v, order: order).map { PlaybackLogic.fillInLine(keys: $0.keys, reading: $0.voice.readingName) },
                  files: catalog.wholeBook(for: v, order: order))
        }
    }

    var body: some View {
        List {
            Section {
                ForEach(groups) { row($0) }
            } header: {
                // The theme's secondary color: the system's gray is under 4.5:1 on the light themes (#719).
                Text("Voices").foregroundStyle(theme.secondaryTextColor)
            } footer: {
                Text(String(localized: "Downloads wait for Wi-Fi. They keep going when the \(device) is locked. A chapter that has played is already on this \(device). Free space on this \(device): \(size(free))."))
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.backgroundColor)
        .screenTitle("Downloads", theme: theme)
        .toolbarBackground(theme.backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .alert("Not enough space", isPresented: Binding(get: { shortOfSpace != nil }, set: { if !$0 { shortOfSpace = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(shortOfSpace ?? "")
        }
        .confirmationDialog(removing.map { String(localized: "Remove \($0.reading) from this \(device)?") } ?? "",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let removing { downloads.remove(voice: removing.id, files: removable(removing)) }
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
                start(g)
                if let j = args.firstIndex(of: "-SVStopAfter"), j + 1 < args.count, let secs = Double(args[j + 1]) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + secs) { downloads.stop(voice: g.id) }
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
        let waiting = downloads.isDownloading(g.id)
        // While it downloads, the line counts what's received of the files still coming too: the book's files all
        // download at once, so few finish until near the end (phone test T13).
        let received = waiting ? downloads.bytesDownloaded(voice: g.id, files: g.files) : stored
        // At the accessibility sizes the buttons go under the words, so neither squeezes the other: side by side,
        // "Download" broke into "Down-load" and the voice's name into "Founda-tion" at AX-XL (the sweep, #719).
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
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
                    Text(String(localized: "Waiting for Wi-Fi: \(size(Int64(received))) of \(size(Int64(g.total)))"))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryTextColor)
                } else if waiting {
                    Text(String(localized: "Downloading: \(size(Int64(received))) of \(size(Int64(g.total)))"))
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
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            // Each button names its voice for VoiceOver, which otherwise hears six alike (voices review, finding 9).
            // Side by side where they fit; at the largest sizes Download and Remove go one under the other (#719 review).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { buttons(g, stored: stored, waiting: waiting) }
                VStack(alignment: .leading, spacing: 0) { buttons(g, stored: stored, waiting: waiting) }
            }
        }
        .font(.subheadline.weight(.medium))
        .tint(theme.accentColor)
        .listRowBackground(theme.cardBackgroundColor)
    }

    /// A row's Stop, or its Download and Remove.
    @ViewBuilder
    private func buttons(_ g: Group, stored: Int, waiting: Bool) -> some View {
        if waiting {
            rowButton("Stop") { downloads.stop(voice: g.id) }
                .accessibilityLabel(String(localized: "Stop downloading \(g.reading)"))
        } else {
            if stored < g.total {
                rowButton("Download") { start(g) }
                    .accessibilityLabel(String(localized: "Download \(g.reading)"))
            }
            // Only when something would go: files another voice's book still needs stay (finding 1).
            if !removable(g).isEmpty {
                rowButton("Remove") { removing = g }
                    .foregroundStyle(theme.secondaryTextColor)
                    .accessibilityLabel(String(localized: "Remove \(g.reading)"))
            }
        }
    }

    /// A row's text button with a full-size tap area, at least 44 points (the sweep found Download at 70 by 18, #719;
    /// AmritBani's rowButton).
    private func rowButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    /// The free-space check, then the download. Counts what's already queued, and leaves 300 MB spare for the
    /// phone (AmritBani downloads review, finding 8). A file already queued, for another voice that shares it, is
    /// counted once, in what's queued (voices review, finding 7).
    private func start(_ g: Group) {
        guard let catalog = dataService.voices else { return }
        let needed = Int64(g.files.filter { downloads.localURL(for: $0) == nil && !downloads.queued.contains($0.file) }
            .reduce(0) { $0 + $1.bytes })
        let room = DownloadStore.freeBytes - Int64(downloads.queuedBytes) - 300_000_000
        guard room >= needed else {
            shortOfSpace = String(localized: "Downloading \(g.reading) needs \(size(needed)). There's room for \(size(max(0, room))). That counts what's already downloading. It also leaves 300 MB free for the \(device).")
            return
        }
        downloads.downloadAll(g.files, voice: g.id, baseURL: catalog.baseUrl)
    }

    /// What Remove would delete for this voice: its files on the phone that no other voice's book needs while that
    /// book is on the phone or downloading (SharedDownloads.toRemove).
    private func removable(_ g: Group) -> Set<String> {
        let books = Dictionary(groups.map { ($0.id, Set($0.files.map(\.file))) }, uniquingKeysWith: { a, _ in a })
        let stored = Set(groups.flatMap(\.files).filter { downloads.localURL(for: $0) != nil }.map(\.file))
        let downloading = Set(groups.map(\.id).filter { downloads.isDownloading($0) })
        return SharedDownloads.toRemove(g.id, books: books, stored: stored, downloading: downloading)
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
