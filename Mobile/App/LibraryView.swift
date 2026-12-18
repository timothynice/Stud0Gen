import SwiftUI
import AVKit
import ImageIO
import Photos

actor ThumbnailLoader {
    static let shared = ThumbnailLoader()
    private var cache: [URL: Data] = [:]
    func load(_ url: URL, video: Bool) async -> Data? {
        if let data = cache[url] { return data }
        let image: CGImage?
        if video {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true; generator.maximumSize = CGSize(width: 800, height: 800)
            image = try? await generator.image(at: .zero).image
        } else if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1000, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        } else { image = nil }
        guard let image else { return nil }
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        let data = bytes as Data
        if cache.count >= 40 { cache.removeAll() }
        cache[url] = data; return data
    }
}

struct MediaThumbnail: View {
    let url: URL
    let video: Bool
    @State private var image: UIImage?
    var body: some View {
        GeometryReader { geometry in
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else { StudioTheme.surface.overlay { Image(systemName: video ? "video" : "photo").foregroundStyle(StudioTheme.muted) } }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }
        .allowsHitTesting(false)
        .task(id: url) {
            if let bytes = await ThumbnailLoader.shared.load(url, video: video), !Task.isCancelled { image = UIImage(data: bytes) }
        }
        .accessibilityHidden(true)
    }
}

struct LibraryView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var filter = "All"
    @State private var query = ""
    @State private var selection: MobileJob?
    @State private var deleteTarget: MobileJob?
    @State private var confirmingRemoval = false
    private var records: [MobileJob] {
        store.completedJobs.filter { job in
            (filter == "All" || (filter == "Videos" ? job.isVideo : !job.isVideo)) &&
            (query.isEmpty || job.request.prompt.localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Your creations").font(StudioTheme.font(28, weight: .semibold))
                Text("Results started here download automatically while connected. You can download other results from your Mac.").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(StudioTheme.muted)
                    TextField("Search your ideas", text: $query).font(StudioTheme.font(13)).accessibilityIdentifier("library-search")
                }.padding(12).background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                Picker("Media filter", selection: $filter) {
                    ForEach(["All", "Images", "Videos"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented)
                if store.macLibraryAvailable {
                    Button {
                        Task { await store.browseMacLibrary() }
                    } label: {
                        Label(store.macLibraryLoaded ? "Refresh Mac library" : "Browse Mac library", systemImage: "desktopcomputer")
                    }.buttonStyle(StudioAction()).disabled(store.busy)
                } else if store.connected && store.authorized {
                    Text("To browse creations started on your Mac, enable library sharing in Reach’s App services settings.")
                        .font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                }
                if records.isEmpty {
                    EmptyWorkspace(symbol: "photo.stack", title: query.isEmpty ? "Room for your imagination" : "No matching creations", detail: query.isEmpty ? "Your completed images and videos appear here. Downloaded results are available even when your Mac is offline." : "Try another search or media filter.")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 320), spacing: 14)], alignment: .leading, spacing: 22) {
                    ForEach(records) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            Button { selection = record } label: { tile(record).contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(record.isVideo ? "Video" : "Image"), \(record.request.prompt), \(store.localURL(record) == nil ? "on Mac" : "saved on this device")")
                            Button(role: .destructive) { deleteTarget = record; confirmingRemoval = true } label: {
                                Label("Remove", systemImage: "trash").font(StudioTheme.font(11)).frame(minHeight: 44)
                            }.disabled(store.busy)
                        }
                    }
                }
                if store.macLibraryOffset != nil {
                    Button("Load more from Mac") { Task { await store.browseMacLibrary(loadMore: true) } }
                        .buttonStyle(StudioAction()).disabled(store.busy)
                }
            }.padding(20).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }.scrollIndicators(.visible).refreshable { await store.refresh() }
            .alert("Remove from this device?", isPresented: $confirmingRemoval, presenting: deleteTarget) { target in
                Button("Remove", role: .destructive) { Task { await store.remove(target) } }
                Button("Keep", role: .cancel) {}
            } message: { target in
                Text("“\(target.request.prompt.prefix(100))” will be removed from this device’s library, along with its downloaded copy. The original stays on your Mac.")
            }
            .sheet(item: $selection) { ResultView(record: $0) }
    }
    private func tile(_ record: MobileJob) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack {
                if let url = store.localURL(record) { MediaThumbnail(url: url, video: record.isVideo) }
                else {
                    StudioTheme.surface.overlay {
                        VStack(spacing: 10) {
                            Image(systemName: record.isVideo ? "video" : "photo").font(.system(size: 26, weight: .light))
                            Label("On your Mac", systemImage: "arrow.down.circle").font(StudioTheme.font(10))
                        }.foregroundStyle(StudioTheme.muted)
                    }
                }
                if record.isVideo, store.localURL(record) != nil { Image(systemName: "play.circle.fill").font(.system(size: 30)).shadow(radius: 3) }
            }.aspectRatio(0.88, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 15))
            Text(record.request.prompt).font(StudioTheme.font(12, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
            HStack {
                Image(systemName: record.isVideo ? "video" : "photo")
                Text(store.localURL(record) == nil ? "On Mac" : "On this device")
                Spacer(minLength: 0)
            }.font(StudioTheme.font(9)).foregroundStyle(StudioTheme.muted)
        }
    }
}

struct ResultView: View {
    let record: MobileJob
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var saving = false
    @State private var photoMessage: String?
    private var current: MobileJob { store.jobs.first { $0.id == record.id } ?? record }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let url = store.localURL(current) {
                        if current.isVideo {
                            VideoPlayer(player: player)
                                .aspectRatio(resultAspect(current), contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 18)).onAppear { player = AVPlayer(url: url) }.onDisappear { player?.pause(); player = nil }
                        } else {
                            ZoomableImage(url: url).frame(height: 380).clipShape(RoundedRectangle(cornerRadius: 18))
                        }
                        HStack(spacing: 12) {
                            ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(StudioAction())
                            Button { Task { await saveToPhotos(url) } } label: { Label("Save to Photos", systemImage: "square.and.arrow.down") }.buttonStyle(StudioAction()).disabled(saving)
                        }
                        if let photoMessage { Text(photoMessage).font(StudioTheme.font(12)).foregroundStyle(StudioTheme.yellow) }
                    } else {
                        EmptyWorkspace(symbol: current.isVideo ? "video" : "photo", title: "Ready on your Mac", detail: "Download this result to view and share it. The original stays in your Mac’s library.")
                        Button { Task { _ = await store.download(current) } } label: {
                            Label(store.busy ? store.activity : "Download result", systemImage: "arrow.down.circle")
                        }.buttonStyle(StudioAction(primary: true)).disabled(!store.connected || !store.authorized || store.busy)
                        if let progress = store.transferProgress { ProgressView(value: progress).tint(StudioTheme.yellow) }
                    }
                    HStack {
                        if let seconds = current.request.extendSeconds {
                            Pill(text: "+\(seconds) s extension")
                        } else {
                            Pill(text: "\(current.request.width ?? 0) × \(current.request.height ?? 0)")
                        }
                        if let seed = current.request.seed { Pill(text: "Seed \(seed)") }
                    }
                    Text(current.request.prompt).font(StudioTheme.font(16))
                    Text(store.models.first(where: { $0.id == current.request.modelID })?.name ?? current.request.modelID).font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                    if current.isVideo && current.hasResult && current.macLibraryItem != true && store.canExtendVideo {
                        Button { store.extend(current); dismiss() } label: {
                            Label("Extend video on Mac", systemImage: "film.stack")
                        }.buttonStyle(StudioAction(primary: true))
                    }
                    Button { store.reuse(current); dismiss() } label: { Label("Use these settings", systemImage: "arrow.uturn.backward") }.buttonStyle(StudioAction())
                    Text("Downloaded copies stay on this device. This is not a synced copy of your Mac library.").font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted)
                }.padding(20).frame(maxWidth: 900).frame(maxWidth: .infinity)
            }.background(StudioTheme.background).navigationTitle(current.isVideo ? "Your video" : "Your image").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }
    private func resultAspect(_ record: MobileJob) -> CGFloat {
        var request = record.request
        var visited: Set<UUID> = [request.id]
        while let source = request.sourceJobID, visited.insert(source).inserted,
              let previous = store.jobs.first(where: { $0.id == source }) {
            request = previous.request
        }
        return CGFloat(request.width ?? 768) / CGFloat(max(1, request.height ?? 512))
    }

    private func saveToPhotos(_ url: URL) async {
        saving = true; defer { saving = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            photoMessage = "Allow Photos access in Settings, or use Share to save elsewhere."; return
        }
        let isVideo = current.isVideo
        do {
            try await PHPhotoLibrary.shared().performChanges {
                if isVideo { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
                else { PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url) }
            }
            photoMessage = "Saved to Photos."
        } catch { photoMessage = error.localizedDescription }
    }
}

/// Native scroll-view zoom keeps the original image's resolution available.
struct ZoomableImage: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> UIScrollView {
        let scroll = FittedImageScrollView(); scroll.minimumZoomScale = 1; scroll.maximumZoomScale = 5
        scroll.delegate = context.coordinator; scroll.backgroundColor = .clear
        let image = UIImageView(); image.tag = 51; image.contentMode = .scaleAspectFit
        scroll.addSubview(image); return scroll
    }
    func updateUIView(_ scroll: UIScrollView, context: Context) {
        guard let image = scroll.viewWithTag(51) as? UIImageView else { return }
        if context.coordinator.url != url {
            scroll.setZoomScale(1, animated: false)
            image.image = UIImage(contentsOfFile: url.path); context.coordinator.url = url
            image.frame = CGRect(origin: .zero, size: scroll.bounds.size); scroll.contentSize = scroll.bounds.size
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator: NSObject, UIScrollViewDelegate {
        var url: URL?
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { scrollView.viewWithTag(51) }
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            guard let view = scrollView.viewWithTag(51) else { return }
            view.center = CGPoint(x: max(scrollView.bounds.width, scrollView.contentSize.width) / 2, y: max(scrollView.bounds.height, scrollView.contentSize.height) / 2)
        }
    }
}

final class FittedImageScrollView: UIScrollView {
    private var fittedSize = CGSize.zero
    override func layoutSubviews() {
        super.layoutSubviews()
        guard fittedSize != bounds.size, let image = viewWithTag(51) else { return }
        fittedSize = bounds.size; setZoomScale(1, animated: false)
        image.frame = CGRect(origin: .zero, size: bounds.size); contentSize = bounds.size
    }
}
