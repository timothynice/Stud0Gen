import SwiftUI
import AVFoundation
import CryptoKit
import H3Core

@MainActor final class Studio: ObservableObject {
    @Published var samplingProgress: RuntimeProgress.Sampling?
    @Published var items: [Generation] = []
    @Published var selected: UUID?
    @Published var prompt = "A red ceramic teapot slowly rotates on a pale oak table in daylight."
    @Published var resolution = "384 × 256"
    @Published var frames = 56
    @Published var mode = "Fast · 4 steps"
    @Published var seed = "42"
    @Published var modelID = "sdxl"
    @Published var negativePrompt = ""
    @Published var steps = 25
    @Published var guidance = 7.0
    @Published var inputImage = ""
    @Published var videoInputs = VideoInputs()
    @Published var inputVideo: String? {
        didSet {
            guard inputVideo != oldValue else { return }
            sourceFPS = nil
            guard let path = inputVideo else { return }
            Task {
                let asset = AVURLAsset(url: URL(fileURLWithPath: path))
                if let track = try? await asset.loadTracks(withMediaType: .video).first,
                   let rate = try? await track.load(.nominalFrameRate), rate.isFinite, (1...120).contains(rate),
                   inputVideo == path {
                    sourceFPS = Int(rate.rounded())
                }
            }
        }
    }
    @Published private(set) var sourceFPS: Int?
    @Published var extendSeconds = 10

    @Published var modelsRoot: String { didSet { preferences.set(modelsRoot, forKey: "drawThingsModelsRoot") } }
    @Published var hiddenModelIDs: Set<String> = []
    var models: [GenerationModel] { ModelCatalog.all.filter { !hiddenModelIDs.contains($0.id) } }
    func setModelVisible(_ choice: GenerationModel, visible: Bool) {
        guard !busy, !downloading, !checking else { return }
        if visible { hiddenModelIDs.remove(choice.id) }
        else {
            guard models.count > 1 else { error = "Keep at least one model in your picker."; return }
            hiddenModelIDs.insert(choice.id)
            if modelID == choice.id, let next = models.first { selectModel(next.id) }
        }
        preferences.set(Array(hiddenModelIDs), forKey: "hiddenModelIDs")
    }
    func modelStorage(_ choice: GenerationModel) -> String {
        let folder = modelFolder(choice)
        let files = choice.backend == .h3 ? manifest.map(\.path) : choice.requiredFiles
        let bytes = files.reduce(Int64(0)) { total, file in
            total + Int64((try? folder.appendingPathComponent(file).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        let size = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return "\(size) on disk · includes shared companion files"
    }
    func trashCheckpoint(_ choice: GenerationModel) {
        guard !busy, !downloading, !checking, choice.backend == .drawThings else { return }
        // Only the selected primary checkpoint. Shared encoders, VAEs and metadata stay intact.
        let file = modelFolder(choice).appendingPathComponent(choice.filename)
        do {
            try FileManager.default.trashItem(at: file, resultingItemURL: nil)
            objectWillChange.send()
        } catch { self.error = "Could not move checkpoint to Trash: \(error.localizedDescription)" }
    }
    func revealModel(_ choice: GenerationModel) {
        let folder = modelFolder(choice)
        NSWorkspace.shared.open(folder)
    }
    /// Attach converted model files by choosing their folder; never rename or mutate checkpoints.
    func addModelFolder() {
        guard chooseDrawThingsModels() else { return }
        for choice in ModelCatalog.all where choice.backend == .drawThings && choice.missingFiles(in: URL(fileURLWithPath: modelsRoot)).isEmpty {
            hiddenModelIDs.remove(choice.id)
        }
        preferences.set(Array(hiddenModelIDs), forKey: "hiddenModelIDs")
    }
    var model: GenerationModel { ModelCatalog.model(id: modelID) ?? ModelCatalog.h3 }
    var engineAvailable: Bool { DrawThingsRunner.executable(resources: resources) != nil }
    func modelStatus(_ model: GenerationModel) -> String {
        if model.backend == .h3 { return ready ? "Installed" : "Setup needed" }
        if model.backend == .ltxDesktop { return LTXInstallation.isReady ? "Installed" : "Local LTX 2.5 setup needed" }
        let root = modelFolder(model)
        let missing = model.missingFiles(in: root)
        return missing.isEmpty ? "Installed" : "Missing \(missing.count) files"
    }
    func selectModel(_ id: String) {
        guard ModelCatalog.model(id: id) != nil else { return }
        modelID = id
        hiddenModelIDs.remove(id)
        preferences.set(Array(hiddenModelIDs), forKey: "hiddenModelIDs")
        preferences.set(id, forKey: "selectedModel")
        let choice = model
        resolution = "\(choice.defaultWidth) × \(choice.defaultHeight)"
        frames = choice.defaultFrames; steps = choice.defaultSteps; guidance = choice.defaultGuidance
        inputImage = ""; videoInputs = VideoInputs(); inputVideo = nil; extendSeconds = 10; negativePrompt = ""; mode = "Fast · 4 steps"
    }
    @discardableResult func chooseDrawThingsModels() -> Bool {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.message = "Choose the folder containing your downloaded generation models."
        if panel.runModal() == .OK, let url = panel.url { modelsRoot = url.path; return true }
        return false
    }
    func chooseInputImage() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff]
        if panel.runModal() == .OK, let url = panel.url { inputImage = url.path }
    }
    @Published var modelRoot: String { didSet { preferences.set(modelRoot, forKey: "modelRoot") } }
    @Published var logs = ""
    @Published var error: String?
    @Published var busy = false
    @Published var importingModel = false
    @Published var downloading = false
    @Published var downloadStatus = ""
    @Published var downloadFraction = 0.0
    @Published var checking = false
    @Published var setup = false
    @Published var credits = false
    @Published var search = ""
    var process: Process?
    var power: NSObjectProtocol?
    var wasCancelled = false
    var verificationCancelled = false
    var downloadProcess: Process?
    var hashTask: Task<String, Error>?
    var startTime = Date()
    var timer: Timer?
    var controlTimer: Timer?
    let library: LibraryStore
    let resources: URL
    let manifest: [ModelFile]
    let preferences: UserDefaults
    let scratchReserveBytes: Int64
    var logFile: FileHandle?
    var pendingLog = ""
    var activeID: UUID?
    var importedModelsHealthy = true
    var libraryHealthy = true
    var lease: LibraryLease?
    var active: Generation? { items.first { $0.id == activeID } }
    var current: Generation? { items.first { $0.id == selected } }
    var filtered: [Generation] { items.filter { search.isEmpty || $0.prompt.localizedCaseInsensitiveContains(search) } }
    var root: URL { URL(fileURLWithPath: modelRoot, isDirectory: true) }
    var ready: Bool { !modelRoot.isEmpty && manifest.allSatisfy { file in
        let url = root.appendingPathComponent(file.path)
        return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(file.size)
    } }
    init(resources suppliedResources: URL? = nil, libraryRoot: URL? = nil, preferences: UserDefaults = .standard, scratchReserveBytes: Int64 = 45 * 1024 * 1024 * 1024) {
        self.preferences = preferences
        self.scratchReserveBytes = scratchReserveBytes
        resources = suppliedResources ?? ProcessInfo.processInfo.environment["STUD0GEN_RESOURCES"].map { URL(fileURLWithPath: $0) } ?? Bundle.main.resourceURL ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")
        manifest = (try? JSONDecoder().decode([ModelFile].self, from: Data(contentsOf: resources.appendingPathComponent("models.json")))) ?? []
        // Preserve pre-rename configuration as read-only migration input.
        let override = ProcessInfo.processInfo.environment["STUD0GEN_LIBRARY"] ?? ProcessInfo.processInfo.environment["H3LOCAL_LIBRARY"]
        let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let support = applicationSupport.appendingPathComponent("Stud0Gen")
        let previous = applicationSupport.appendingPathComponent("H3 Local")
        library = LibraryStore(root: libraryRoot ?? override.map { URL(fileURLWithPath: $0) } ?? support)
        modelsRoot = ProcessInfo.processInfo.environment["STUD0GEN_MODELS_ROOT"] ?? preferences.string(forKey: "drawThingsModelsRoot") ?? "/Volumes/Fast HD/AIModels"
        modelRoot = preferences.string(forKey: "modelRoot") ?? (UserDefaults.standard.persistentDomain(forName: "com.timothynice.h3local")?["modelRoot"] as? String) ?? ""
        do { lease = try LibraryLease(root: library.root) } catch { libraryHealthy = false; self.error = error.localizedDescription }
        if libraryHealthy, libraryRoot == nil, override == nil, !FileManager.default.fileExists(atPath: library.index.path), FileManager.default.fileExists(atPath: previous.appendingPathComponent("generations.json").path) {
            do {
                // Copy first; the previous app's library and files remain intact.
                try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
                let generations = previous.appendingPathComponent("Generations")
                if FileManager.default.fileExists(atPath: generations.path), !FileManager.default.fileExists(atPath: support.appendingPathComponent("Generations").path) {
                    try FileManager.default.copyItem(at: generations, to: support.appendingPathComponent("Generations"))
                }
                var migrated = try LibraryStore(root: previous).load()
                for i in migrated.indices {
                    for key in [\Generation.output, \Generation.preview, \Generation.thumbnail, \Generation.inputImage] {
                        let path = migrated[i][keyPath: key]
                        if path.hasPrefix(previous.path + "/") { migrated[i][keyPath: key] = support.path + path.dropFirst(previous.path.count) }
                    }
                }
                try library.save(migrated)
            } catch { libraryHealthy = false; self.error = "Could not copy the previous H3 library: \(error.localizedDescription)" }
        }
        if modelRoot.isEmpty && suppliedResources == nil {
            let existing = "/Volumes/Fast HD/AIModels/h3-ncnn"
            if FileManager.default.fileExists(atPath: existing + "/h3/NOTICE") { modelRoot = existing }
        }
        ModelCatalog.customModels = []
        if libraryHealthy {
            do { ModelCatalog.customModels = try ImportedModelStore(root: library.root).load() }
            catch { importedModelsHealthy = false; self.error = "Could not read imported models: \(error.localizedDescription)" }
        }
        do { items = try library.load() } catch { libraryHealthy = false; self.error = "Could not read the generation library: \(error.localizedDescription). Your files have been preserved. Repair or move generations.json in the library folder before relaunching." }
        if libraryHealthy {
            for i in items.indices where ["Generating", "Converting", "Queued"].contains(items[i].state) {
                items[i].state = "Interrupted"; items[i].detail = "The app closed before this generation completed. Reuse its settings to try again."
            }
        }
        hiddenModelIDs = Set(preferences.stringArray(forKey: "hiddenModelIDs") ?? [])
        selectModel(suppliedResources == nil ? (preferences.string(forKey: "selectedModel") ?? "flux2-klein") : "h3")
        selected = items.first?.id
        persist()
        startAgentControl()
    }
    func persist() { guard libraryHealthy else { return }; do { try library.save(items) } catch { self.error = "Could not save history: \(error.localizedDescription)" } }
    func chooseModels() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.message = "Select the folder containing h3 and adapters. You can also select the h3 folder itself."
        if panel.runModal() == .OK, let url = panel.url {
            modelRoot = (url.lastPathComponent == "h3" ? url.deletingLastPathComponent() : url).path
        }
    }
    func missingDescription() -> String {
        guard !manifest.isEmpty else { return "The model manifest is missing. Reinstall Stud0Gen." }
        let missing = manifest.filter { (try? root.appendingPathComponent($0.path).resourceValues(forKeys: [.fileSizeKey]).fileSize) != Int($0.size) }
        return missing.isEmpty ? "All \(manifest.count) required files found. Use Verify to check weight hashes." : "\(missing.count) files need downloading or repair."
    }
    func reuse(_ item: Generation) {
        selectModel(item.modelID); negativePrompt = item.negativePrompt; steps = item.steps; guidance = item.guidance
        videoInputs = item.videoInputs ?? VideoInputs()
        inputImage = item.inputImage
        if !inputImage.isEmpty, !FileManager.default.fileExists(atPath: inputImage) {
            let saved = library.root.appendingPathComponent("Generations/\(item.id.uuidString)")
                .appendingPathComponent(URL(fileURLWithPath: inputImage).lastPathComponent)
            if FileManager.default.fileExists(atPath: saved.path) { inputImage = saved.path }
        }
        func restoredImage(_ path: String) -> String {
            if FileManager.default.fileExists(atPath: path) { return path }
            let saved = library.root.appendingPathComponent("Generations/\(item.id.uuidString)").appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent)
            return FileManager.default.fileExists(atPath: saved.path) ? saved.path : path
        }
        if let end = videoInputs.endImage { videoInputs.endImage = restoredImage(end) }
        for index in videoInputs.keyframes.indices { videoInputs.keyframes[index].imagePath = restoredImage(videoInputs.keyframes[index].imagePath) }
        inputVideo = item.inputVideo; extendSeconds = item.extendSeconds ?? 10
        prompt = item.prompt; resolution = "\(item.width) × \(item.height)"; frames = item.frames; seed = "\(item.seed)"; mode = item.mode
    }
    func append(_ raw: String) {
        let text = raw.replacingOccurrences(of: "\u{001B}\\[[0-9;?]*[ -/]*[@-~]", with: "", options: .regularExpression).replacingOccurrences(of: "\r", with: "\n")
        logs += text
        if logs.count > 100_000 { logs = String(logs.suffix(80_000)) }
        if let data = text.data(using: .utf8) { try? logFile?.write(contentsOf: data) }
        pendingLog += text
        let parts = pendingLog.components(separatedBy: "\n"); pendingLog = parts.last ?? ""
        // Terminal progress can arrive without a newline or split across pipe reads.
        for line in parts.dropLast() + (pendingLog.isEmpty ? [] : [pendingLog]) {
            var stage = RuntimeProgress.stage(line)
            if line.hasPrefix("DiT ") && line.contains("/") { stage = "Generating · " + line }
            if line.contains("Sampling") { stage = line.trimmingCharacters(in: .whitespacesAndNewlines) }
            else if line.contains("Processing") { stage = "Encoding and loading model · " + line.trimmingCharacters(in: .whitespacesAndNewlines) }
            else if line.contains("Finishing") { stage = "Saving generated media" }
            if line.hasPrefix("loading ") { stage = "Loading " + line.dropFirst(8) }
            let sampling = RuntimeProgress.sampling(line)
            if let detail = sampling?.label ?? stage, let i = items.firstIndex(where: { $0.id == activeID }) {
                samplingProgress = sampling
                items[i].detail = detail
            }
        }
    }
    func canExtend(_ job: Generation) -> Bool {
        job.mediaKind == .video && ["Completed", "Imported"].contains(job.state)
            && FileManager.default.fileExists(atPath: job.preview)
    }

    func extend(_ job: Generation) {
        let path = job.preview
        guard canExtend(job) else {
            error = "This job has no video to extend."; return
        }
        selectModel(GenerationPresets.ltx25)
        inputVideo = path
        prompt = job.prompt
    }

    func start(requested: Generation? = nil) {
        guard libraryHealthy else { error = "Repair the generation library before starting a new generation."; return }
        guard !busy, !downloading, !checking else { return }
        do {
            if let requested { reuse(requested) }
            if model.backend == .h3 {
                guard !manifest.isEmpty, ready else { setup = true; throw H3Error.invalid(missingDescription()) }
            } else if model.backend == .ltxDesktop {
                guard LTXInstallation.isReady else { setup = true; throw H3Error.invalid("The local LTX 2.5 engine needs its model files. See LTX 2.5 in Model setup.") }
            } else {
                guard engineAvailable else { setup = true; throw H3Error.invalid("Open Model setup and install the local inference engine first.") }
                guard modelStatus(model) == "Installed" else { setup = true; throw H3Error.invalid("Some files for \(model.name) are missing. Choose your downloaded model folder in Model setup.") }
            }
            let dimensions = resolution.components(separatedBy: CharacterSet(charactersIn: "×xX*")).compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            guard dimensions.count == 2 else { throw H3Error.invalid("Enter a canvas as width × height, for example 1024 × 1024.") }
            guard let number = UInt32(seed) else { throw H3Error.invalid("Seed must be a whole number from 0 to 4,294,967,295.") }
            let samplingSteps = model.backend == .h3 ? (mode.hasPrefix("Fast") ? 4 : 49) : steps
            var job = Generation(prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines), width: dimensions[0], height: dimensions[1], frames: frames, seed: number, mode: mode, modelID: modelID, negativePrompt: negativePrompt, steps: samplingSteps, guidance: guidance, fps: model.fps, inputImage: inputImage)
            job.videoInputs = model.backend == .ltxDesktop && inputVideo == nil ? videoInputs : nil
            job.inputVideo = inputVideo; job.extendSeconds = inputVideo == nil ? nil : extendSeconds
            if let requested { job.id = requested.id }
            try job.validate()
            if model.backend == .h3 {
            let memory = ProcessInfo.processInfo.physicalMemory / (1024 * 1024 * 1024)
            guard memory >= 48 else { throw H3Error.invalid("This release requires at least 48 GB of unified memory. The tested configuration is an M4 Max with 64 GB or more.") }
            let scratch = root.appendingPathComponent("work", isDirectory: true)
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            let free = (try FileManager.default.attributesOfFileSystem(forPath: scratch.path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
            guard free >= scratchReserveBytes else { throw H3Error.invalid("The model drive needs at least 45 GiB of free scratch space.") }
            }
            let folder = library.root.appendingPathComponent("Generations/\(job.id.uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let path = job.inputVideo {
                let original = URL(fileURLWithPath: path)
                let saved = folder.appendingPathComponent("source.\(original.pathExtension.lowercased())")
                try FileManager.default.copyItem(at: original, to: saved)
                job.inputVideo = saved.path
            }
            if !job.inputImage.isEmpty {
                let original = URL(fileURLWithPath: job.inputImage)
                let saved = folder.appendingPathComponent("input.\(original.pathExtension)")
                try FileManager.default.copyItem(at: original, to: saved)
                job.inputImage = saved.path
            }
            try job.videoInputs?.preserve(in: folder)
            job.output = folder.appendingPathComponent(model.backend == .h3 ? "video.webm" : (model.mediaKind == .image ? "image.png" : "video.mp4")).path
            job.preview = model.backend == .h3 ? folder.appendingPathComponent("video.mp4").path : job.output
            job.thumbnail = folder.appendingPathComponent("poster.jpg").path
            job.state = "Generating"; job.detail = "Starting \(model.name)"
            let task: Process
            if model.backend == .h3 {
                let runtime = resources.appendingPathComponent("bin/h3-ncnn-vulkan")
                guard FileManager.default.isExecutableFile(atPath: runtime.path) else { throw H3Error.invalid("The bundled H3 runtime is missing.") }
                task = Process(); task.executableURL = runtime
                task.arguments = job.arguments(models: root, output: URL(fileURLWithPath: job.output), ram: 16384, vram: 24576)
                let scratch = root.appendingPathComponent("work", isDirectory: true)
                var env = ProcessInfo.processInfo.environment
                for key in Array(env.keys) where key.hasPrefix("H3_") || key.hasPrefix("NCNN_") || key.hasPrefix("DYLD_") { env.removeValue(forKey: key) }
                env["H3_WEIGHT_TMPDIR"] = scratch.path; env["TMPDIR"] = scratch.path
                env["NCNN_INITIALIZE_WEIGHT_FILE"] = "1"; env["MVK_CONFIG_LOG_LEVEL"] = "1"
                task.environment = env
            } else if model.backend == .ltxDesktop {
                task = try LTXRunner.makeProcess(job: job, resources: resources)
            } else {
                task = try DrawThingsRunner.makeProcess(job: job, models: modelFolder(model), output: URL(fileURLWithPath: job.output), resources: resources)
            }
            task.currentDirectoryURL = folder
            samplingProgress = nil
            logs = ""; pendingLog = ""; wasCancelled = false; activeID = job.id; selected = job.id
            let logURL = folder.appendingPathComponent("runtime.log")
            FileManager.default.createFile(atPath: logURL.path, contents: nil); logFile = try FileHandle(forWritingTo: logURL)
            items.insert(job, at: 0); busy = true; startTime = Date(); persist()
            power = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Generating locally with Stud0Gen")
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in
                guard let self, let i = self.items.firstIndex(where: { $0.id == self.activeID }) else { return }
                self.items[i].elapsed = Date().timeIntervalSince(self.startTime)
            } }
            process = task
            launch(task) { [weak self] code in self?.generationExited(code) }
        } catch { self.error = error.localizedDescription }
    }
    func launch(_ task: Process, completion: @escaping (Int32) -> Void) {
        // Both streams are continuously drained through one pipe, including the final tail.
        let pipe = Pipe(); task.standardOutput = pipe; task.standardError = pipe
        let source = pipe.fileHandleForReading
        source.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if !data.isEmpty { Task { @MainActor in self?.append(String(decoding: data, as: UTF8.self)) } }
        }
        task.terminationHandler = { [weak self] ended in
            source.readabilityHandler = nil
            let tail = source.readDataToEndOfFile()
            Task { @MainActor in
                if !tail.isEmpty { self?.append(String(decoding: tail, as: UTF8.self)) }
                completion(ended.terminationStatus)
            }
        }
        do { try task.run() } catch { append(error.localizedDescription); completion(-1) }
    }
    func generationExited(_ code: Int32) {
        if wasCancelled { finish("Cancelled", "Generation cancelled. No automatic retry."); return }
        guard code == 0, let job = active, FileManager.default.fileExists(atPath: job.output) else {
            finish("Failed", "Runtime exited with code \(code). Open the log for details."); return
        }
        samplingProgress = nil
        if job.model.backend != .h3 {
            if job.mediaKind == .image {
                guard let image = NSImage(contentsOfFile: job.output), let tiff = image.tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: tiff), let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else {
                    finish("Failed", "The runtime output could not be read as an image."); return
                }
                do { try data.write(to: URL(fileURLWithPath: job.thumbnail)); finish("Completed", "Image ready · \(job.model.name)") }
                catch { finish("Preview failed", error.localizedDescription) }
            } else { makePoster(job) }
            return
        }
        if let i = items.firstIndex(where: { $0.id == activeID }) { items[i].state = "Converting"; items[i].detail = "Preparing MP4 playback"; persist() }
        let task = Process(); task.executableURL = resources.appendingPathComponent("bin/ffmpeg")
        task.arguments = ["-nostdin", "-y", "-i", job.output, "-c:v", "h264_videotoolbox", "-b:v", "6M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", "-metadata", "comment=AI generated with Stud0Gen", job.preview]
        process = task
        launch(task) { [weak self] code in
            guard let self else { return }
            if self.wasCancelled { self.finish("Cancelled", "Preview conversion cancelled. Original WebM preserved."); return }
            guard code == 0 else { self.finish("Preview failed", "Video generated; MP4 conversion failed. Original WebM and log are available."); return }
            self.makePoster(job)
        }
    }
    func makePoster(_ job: Generation) {
        let asset = AVURLAsset(url: URL(fileURLWithPath: job.preview))
        Task {
            do {
                let duration = try await asset.load(.duration)
                guard duration.seconds.isFinite, duration.seconds > 0 else { throw H3Error.invalid("The converted video has no duration.") }
                let generator = AVAssetImageGenerator(asset: asset); generator.appliesPreferredTrackTransform = true
                let (image, _) = try await generator.image(at: .zero)
                let bitmap = NSBitmapImageRep(cgImage: image)
                if let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) { try jpeg.write(to: URL(fileURLWithPath: job.thumbnail)) }
                finish("Completed", "Video ready · \(String(format: "%.2f", duration.seconds)) seconds")
            } catch { finish("Preview failed", "Video generated but preview validation failed: \(error.localizedDescription)") }
        }
    }
    func finish(_ state: String, _ detail: String) {
        if let i = items.firstIndex(where: { $0.id == activeID }) { items[i].state = state; items[i].detail = detail; items[i].elapsed = Date().timeIntervalSince(startTime) }
        if let job = active { try? ControlStore(root: library.root).writeStatus(ControlStatus(generation: job)) }
        timer?.invalidate(); timer = nil
        if let power { ProcessInfo.processInfo.endActivity(power) }; power = nil
        try? logFile?.close(); logFile = nil
        samplingProgress = nil
        process = nil; busy = false; activeID = nil; persist()
    }
    func cancel() {
        guard let process, process.isRunning else { return }; wasCancelled = true
        process.terminate()
        // The runtime is one native child process. Escalate only for this PID if it ignores SIGTERM.
        let pid = process.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak process] in if process?.isRunning == true { kill(pid, SIGKILL) } }
    }
    func importVideos() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.mpeg4Movie, .png, .jpeg, .webP]; panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { for url in panel.urls { importVideo(url) } }
    }
    func importVideo(_ url: URL) {
        guard libraryHealthy else { error = "The generation library is unavailable or open in another instance."; return }
        let isImage = NSImage(contentsOf: url) != nil && url.pathExtension.lowercased() != "mp4"
        var job = Generation(prompt: url.deletingPathExtension().lastPathComponent, modelID: isImage ? "sdxl" : "h3")
        if isImage, let image = NSImage(contentsOf: url), let bitmap = image.representations.first {
            job.width = bitmap.pixelsWide; job.height = bitmap.pixelsHigh; job.frames = 1
        }
        job.state = "Imported"; job.detail = "Imported media · generation settings unavailable"; job.mode = "Imported"
        let folder = library.root.appendingPathComponent("Generations/\(job.id)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let dest = folder.appendingPathComponent(isImage ? "image.\(url.pathExtension)" : "video.mp4"); try FileManager.default.copyItem(at: url, to: dest)
            job.preview = dest.path; job.output = dest.path; job.thumbnail = folder.appendingPathComponent("poster.jpg").path
            items.insert(job, at: 0); selected = job.id; persist()
            let item = job
            if isImage {
                if let image = NSImage(contentsOf: dest), let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let data = bitmap.representation(using: .jpeg, properties: [:]) { try? data.write(to: URL(fileURLWithPath: job.thumbnail)) }
                objectWillChange.send(); return
            }
            Task {
                if let (image, _) = try? await AVAssetImageGenerator(asset: AVURLAsset(url: dest)).image(at: .zero), let data = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [:]) { try? data.write(to: URL(fileURLWithPath: item.thumbnail)); objectWillChange.send() }
            }
        } catch { self.error = error.localizedDescription }
    }
    func export(_ job: Generation) {
        let path = FileManager.default.fileExists(atPath: job.preview) ? job.preview : job.output
        guard FileManager.default.fileExists(atPath: path) else { error = "The generated file is unavailable."; return }
        let panel = NSSavePanel(); panel.nameFieldStringValue = "Stud0Gen-\(job.id.uuidString.prefix(8)).\(URL(fileURLWithPath: path).pathExtension)"
        if panel.runModal() == .OK, let url = panel.url {
            do { if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }; try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: url) } catch { self.error = error.localizedDescription }
        }
    }
    func remove(_ job: Generation) {
        guard libraryHealthy else { error = "The generation library is unavailable or open in another instance."; return }
        guard job.id != activeID else { return }
        let folder = library.root.appendingPathComponent("Generations/\(job.id.uuidString)")
        do { if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.trashItem(at: folder, resultingItemURL: nil) }; items.removeAll { $0.id == job.id }; if selected == job.id { selected = items.first?.id }; persist() } catch { self.error = error.localizedDescription }
    }
    func verifyModels(download: Bool) {
        guard !busy, !downloading, !checking else { return }
        guard !modelRoot.isEmpty, !manifest.isEmpty else { error = "Choose a model folder first."; return }
        checking = !download; downloading = download; verificationCancelled = false
        let files = manifest, folder = root
        Task {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let missingBytes = files.reduce(Int64(0)) { sum, file in
                    let size = (try? folder.appendingPathComponent(file.path).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    return sum + max(0, file.size - Int64(size))
                }
                if download {
                    let free = (try FileManager.default.attributesOfFileSystem(forPath: folder.path)[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
                    guard free > missingBytes + scratchReserveBytes else { throw H3Error.invalid("This drive needs room for the missing model files plus 45 GiB of generation scratch space.") }
                }
                for (index, file) in files.enumerated() {
                    if verificationCancelled { throw CancellationError() }
                    downloadStatus = "\(index + 1)/\(files.count) · \(file.path)"; downloadFraction = Double(index) / Double(files.count)
                    let dest = folder.appendingPathComponent(file.path)
                    if (try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize) != Int(file.size) {
                        guard download else { throw H3Error.invalid("Missing or incomplete: \(file.path). Use Download / repair.") }
                        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                        let partial = dest.appendingPathExtension("partial")
                        let code: Int32 = try await withCheckedThrowingContinuation { continuation in
                            let task = Process(); task.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
                            task.arguments = ["--fail", "--location", "--retry", "3", "--connect-timeout", "30", "--continue-at", "-", "--output", partial.path, file.url]
                            let log = folder.appendingPathComponent("download.log")
                            if !FileManager.default.fileExists(atPath: log.path) { FileManager.default.createFile(atPath: log.path, contents: nil) }
                            let handle = try? FileHandle(forWritingTo: log); _ = try? handle?.seekToEnd(); task.standardOutput = handle; task.standardError = handle
                            task.terminationHandler = { task in try? handle?.close(); continuation.resume(returning: task.terminationStatus) }
                            downloadProcess = task
                            do { try task.run() } catch { continuation.resume(throwing: error) }
                        }
                        downloadProcess = nil
                        if verificationCancelled { throw CancellationError() }
                        guard code == 0, (try? partial.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(file.size) else { throw H3Error.invalid("Download interrupted: \(file.path). Partial data was saved; try Download / repair to resume. See download.log in the model folder.") }
                        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
                        try FileManager.default.moveItem(at: partial, to: dest)
                    }
                    if let expected = file.sha256 {
                        downloadStatus = "Checking SHA-256 · \(file.path)"
                        let hash = Task.detached(priority: .utility) { () throws -> String in
                            let handle = try FileHandle(forReadingFrom: dest); defer { try? handle.close() }
                            var hash = SHA256()
                            while let data = try handle.read(upToCount: 8 * 1024 * 1024), !data.isEmpty { try Task.checkCancellation(); hash.update(data: data) }
                            return hash.finalize().map { String(format: "%02x", $0) }.joined()
                        }
                        hashTask = hash
                        let actual = try await hash.value
                        hashTask = nil
                        guard actual == expected else {
                            // Quarantine a bad file so Repair will fetch it rather than repeatedly trusting its size.
                            let bad = dest.appendingPathExtension("invalid-\(UUID().uuidString)")
                            try FileManager.default.moveItem(at: dest, to: bad)
                            throw H3Error.invalid("SHA-256 mismatch: \(file.path). The invalid file was preserved as \(bad.lastPathComponent). Use Download / repair to replace it.")
                        }
                    }
                }
                downloadFraction = 1; downloadStatus = "All files verified. Ready to generate."
            } catch is CancellationError { downloadStatus = "Stopped. Partial downloads are saved for resuming." }
            catch { self.error = error.localizedDescription; downloadStatus = "Setup needs attention." }
            checking = false; downloading = false; downloadProcess = nil; hashTask = nil
        }
    }
    func stopDownload() { verificationCancelled = true; downloadProcess?.terminate(); hashTask?.cancel() }
}
