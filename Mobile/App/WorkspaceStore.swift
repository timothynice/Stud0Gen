import SwiftUI
import Combine
import ReachKit
import UIKit

@MainActor
final class WorkspaceStore: ObservableObject {
    let peer: ReachPeer
    let connection: ReachServiceConnection
    let transfers: ReachServiceTransfers
    let files: WorkspaceFiles
    #if DEBUG
    private let destinations = SavedMacStore(namespace: "design.timothynice.studi0gen.mobile.macs")
    private let independentReview = CommandLine.arguments.contains("--integration-review")
    #endif
    private let connector = ReachAutoConnector()
    private var observation: AnyCancellable?
    #if DEBUG
    private var reviewObservation: AnyCancellable?
    #endif
    private var pollTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var sessionID = UUID()
    private var operationID: UUID?
    private var refreshID: UUID?
    private var mutationRevision = 0
    private var wantsConnection = false
    private var foreground = true
    private var initialRelay: ReachRelayConfiguration?
    private var selectedMac: SavedMac?
    private var retryCount = 0
    private var olderPollIndex = 0
    private var automaticRetryAfter: [UUID: Date] = [:]
    @Published private(set) var savedMacs: [SavedMac] = []
    @Published private(set) var hostID: String?
    @Published private(set) var hostName = "Your Mac"
    @Published private(set) var models: [ReachRemoteModel] = []
    @Published private(set) var jobs: [MobileJob] = []
    @Published private(set) var authorized = false
    @Published private(set) var macLibraryAvailable = false
    @Published private(set) var macLibraryOffset: Int?
    @Published private(set) var macLibraryLoaded = false
    @Published private(set) var busy = false
    @Published private(set) var transferProgress: Double?
    @Published private(set) var activity = ""
    @Published var error: String?
    @Published var notice: String?
    @Published var draft: GenerationDraft {
        didSet {
            if let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: "mobileDraft") }
            for id in oldValue.videoImageIDs.subtracting(draft.videoImageIDs) { try? FileManager.default.removeItem(at: videoImageURL(id)) }
        }
    }
    @Published var reference: Data? {
        didSet {
            let url = files.root.appendingPathComponent("draft-reference.png")
            do {
                if let reference { try files.write(reference, to: url) }
                else if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            } catch { self.error = "Could not save the draft reference on this device." }
        }
    }
    @Published private(set) var unreadResultIDs: Set<UUID> = []
    @Published var selectedTab = 0 {
        didSet { if selectedTab == 2 { setUnreadResults([]) } }
    }
    var unreadResultCount: Int { completedJobs.filter { unreadResultIDs.contains($0.id) }.count }
    var connected: Bool { peer.connected }
    var canGenerate: Bool {
        connected && authorized && !busy && model != nil &&
        (reference == nil || model?.supportsInputImage == true) && !jobs.contains(where: { !$0.confirmed })
    }
    var model: ReachRemoteModel? { models.first { $0.id == draft.modelID && $0.mediaKind.lowercased() == draft.kind } }
    var activeJobs: [MobileJob] { jobs.filter { $0.active } }
    var completedJobs: [MobileJob] {
        jobs.filter { $0.hasResult && ($0.macLibraryItem != true || macLibraryAvailable || localURL($0) != nil) }
    }
    var stateText: String { connected ? (authorized ? "Mac connected" : "Approve access on Mac") : peer.state }

    init(root: URL? = nil) {
        let defaultRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Studi0Gen/Workspace", isDirectory: true)
        #if DEBUG
        let isPreview = CommandLine.arguments.contains("--ui-preview")
        files = WorkspaceFiles(root: root ?? (isPreview ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) : defaultRoot))
        #else
        files = WorkspaceFiles(root: root ?? defaultRoot)
        #endif
        peer = ReachPeer(role: .client, name: "Studi0Gen · \(UIDevice.current.name)", storageNamespace: "design.timothynice.studi0gen.mobile.identity")
        peer.serviceOnly = true
        #if DEBUG
        peer.reuseReachPhonePairing = !independentReview
        #else
        peer.reuseReachPhonePairing = true
        #endif
        connection = ReachServiceConnection(peer: peer)
        transfers = ReachServiceTransfers(connection: connection)
        draft = UserDefaults.standard.data(forKey: "mobileDraft").flatMap { try? JSONDecoder().decode(GenerationDraft.self, from: $0) } ?? GenerationDraft()
        if draft.sourceJobID == nil {
            reference = try? Data(contentsOf: files.root.appendingPathComponent("draft-reference.png"))
        }
        reloadMacs()
        if let last = UserDefaults.standard.string(forKey: "lastWorkspaceHost"), last.count == 64, last.allSatisfy({ $0.isHexDigit }) {
            let mac = savedMacs.first { $0.id == last }
            hostID = last; hostName = mac?.name ?? UserDefaults.standard.string(forKey: "lastWorkspaceName") ?? "Your Mac"; selectedMac = mac
            jobs = files.load([MobileJob].self, name: "jobs.json", hostID: last) ?? []
            let removed = Set(files.load([UUID].self, name: "removed-jobs.json", hostID: last) ?? [])
            jobs.removeAll { removed.contains($0.id) }
            restoreUnreadResults(hostID: last)
        }
        restoreSelection()
        #if DEBUG
        if isPreview {
            let host = String(repeating: "0", count: 64)
            hostID = host
            if ProcessInfo.processInfo.environment["STUDIO_REVIEW_REFERENCE_CATALOG"] == "1" {
                let catalog = Data("""
                [{"id":"ernie-turbo","name":"ERNIE Image Turbo","mediaKind":"image","supportsInputImage":false,"defaultWidth":512,"defaultHeight":512,"defaultFrames":1,"defaultSteps":4,"defaultGuidance":1},
                 {"id":"sdxl","name":"SDXL","mediaKind":"image","supportsInputImage":true,"defaultWidth":512,"defaultHeight":512,"defaultFrames":1,"defaultSteps":4,"defaultGuidance":7}]
                """.utf8)
                if let fixture = try? JSONDecoder().decode([ReachRemoteModel].self, from: catalog), let unsupported = fixture.first {
                    models = fixture
                    draft.apply(unsupported)
                }
            }
            if ProcessInfo.processInfo.environment["STUDIO_REVIEW_VIDEO_INPUTS"] == "1" {
                let catalog = Data("""
                [{"id":"ltx25-fast","name":"LTX 2.5 Fast","mediaKind":"video","supportsInputImage":true,"supportsVideoInputs":true,"defaultWidth":1024,"defaultHeight":576,"defaultFrames":121,"defaultSteps":8,"defaultGuidance":1}]
                """.utf8)
                if let fixture = try? JSONDecoder().decode([ReachRemoteModel].self, from: catalog), let model = fixture.first { models = fixture; draft.apply(model); draft.prompt = "A yellow teapot turns in warm light." }
            }
            let image = ReachGenerationRequest(modelID: "sdxl", prompt: "Tall watercolor", frames: 49)
            let video = ReachGenerationRequest(modelID: "h3", prompt: "An animated shoreline", frames: 22)
            jobs = [(image, "png"), (video, "mp4")].map { request, ext in
                MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Completed", detail: "",
                    hasResult: true, resultExtension: ext), createdAt: Date(), confirmed: true)
            }
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let bytes = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 500), format: format).pngData { context in
                UIColor.systemOrange.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 100, height: 500))
            }
            if let url = files.output(hostID: host, job: jobs[0]) { try? files.write(bytes, to: url) }
            if ProcessInfo.processInfo.environment["STUDIO_REVIEW_QUEUE"] == "1" {
                let request = ReachGenerationRequest(modelID: "sdxl", prompt: "Paint a harbor", negativePrompt: "Fog",
                    width: 512, height: 768, steps: 25, guidance: 7, seed: 42, referenceID: UUID())
                jobs.append(MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Queued",
                    detail: "Waiting for the Mac", queuePosition: 1), createdAt: Date(), confirmed: true))
                try? files.write(bytes, to: files.reference(hostID: host, id: request.id))
                unreadResultIDs = [image.id]
            }
        }
        if CommandLine.arguments.contains("--integration-review") {
            reviewObservation = peer.$pairingCode.sink { code in
                guard let code else { return }
                let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("review-pairing.txt")
                try? code.write(to: url, atomically: true, encoding: .utf8)
            }
        }
        #endif
        observation = peer.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        peer.onIdentityVerified = { [weak self] in
            self?.connector.identityVerified()
            self?.retryTask?.cancel(); self?.retryTask = nil
        }
        peer.onAuthenticated = { [weak self] in self?.authenticated() }
        peer.onDisconnected = { [weak self] in self?.disconnected() }
        peer.onConnectionFailure = { [weak self] message in
            guard let self, self.wantsConnection, self.foreground else { return }
            self.notice = message
            if !self.connector.failed() { self.scheduleRetry() }
        }
        peer.onMessage = { [weak self] message in
            guard let self else { return }
            switch message {
            case .serviceResponse(let response): self.connection.receive(response)
            case .connectionProfile(let relay):
                #if DEBUG
                guard self.independentReview, var mac = self.selectedMac, self.peer.connected,
                      mac.identity == self.peer.remoteIdentity else { return }
                mac.relay = relay; self.remember(mac)
                #endif
            default: break
            }
        }
    }
    private func reloadMacs() {
        #if DEBUG
        if independentReview { savedMacs = destinations.load(); return }
        #endif
        do { savedMacs = try ReachPhonePairing.savedMacs() }
        catch {
            savedMacs = []
            notice = "Couldn’t read the saved pairing. Open Reach on this device and try again."
        }
    }
    private func restoreSelection() {
        let last = UserDefaults.standard.string(forKey: "lastWorkspaceHost")
        let prior = selectedMac?.id ?? last
        selectedMac = savedMacs.first { $0.id == prior } ?? (savedMacs.count == 1 ? savedMacs.first : nil)
        wantsConnection = selectedMac != nil && !UserDefaults.standard.bool(forKey: "workspaceManualDisconnect")
    }
    func activate() {
        foreground = true
        reloadMacs()
        if peer.reuseReachPhonePairing, let current = selectedMac,
           !savedMacs.contains(where: { $0.id == current.id }) {
            wantsConnection = false
            retryTask?.cancel(); retryTask = nil; connector.cancel(); peer.disconnect()
            selectedMac = nil
        }
        restoreSelection()
        peer.browse()
        #if DEBUG
        if independentReview, !wantsConnection,
           let text = ProcessInfo.processInfo.environment["STUDIO_REVIEW_PORT"], let port = UInt16(text) {
            prepare(); peer.connect(host: "127.0.0.1", port: port); startPolling(); return
        }
        #endif
        if wantsConnection, let mac = selectedMac, !peer.hasActiveTransport { connect(mac) }
        startPolling()
    }
    func background() {
        foreground = false; retryTask?.cancel(); retryTask = nil; pollTask?.cancel(); connector.cancel()
        peer.disconnect()
    }
    func connect(_ mac: SavedMac) {
        // Use the current route from the shared record rather than a stale UI selection.
        reloadMacs()
        guard let saved = savedMacs.first(where: { $0.id == mac.id }) else { return }
        prepare(); attemptConnection(saved)
    }
    private func attemptConnection(_ mac: SavedMac) {
        selectedMac = mac; initialRelay = mac.relay; hostName = mac.name
        let local = peer.discoveredHosts.first { $0.identityID == mac.id }
        connector.start(local: local.map { host in { [weak self] in self?.peer.connect(to: host, expectedIdentity: mac.identity) } },
            relay: mac.relay.map { relay in { [weak self] in self?.peer.connectRelay(url: relay.url, room: relay.room, expectedIdentity: mac.identity) } })
        if local == nil && mac.relay == nil { notice = "This Mac isn’t nearby. Open Reach on your Mac and configure Remote Access for use away from home."; scheduleRetry() }
    }
    private func prepare() {
        wantsConnection = false; connector.cancel(); retryTask?.cancel(); retryTask = nil; peer.disconnect()
        wantsConnection = true; UserDefaults.standard.set(false, forKey: "workspaceManualDisconnect")
        retryCount = 0; error = nil; notice = nil
    }
    func disconnect() {
        wantsConnection = false; UserDefaults.standard.set(true, forKey: "workspaceManualDisconnect")
        retryTask?.cancel(); retryTask = nil; connector.cancel(); peer.disconnect()
    }
    private func authenticated() {
        guard let identity = peer.remoteIdentity else { return }
        sessionID = UUID(); refreshID = nil; connection.authenticated(); operationID = nil; busy = false; authorized = false
        retryTask?.cancel(); retryTask = nil; retryCount = 0
        let mac = SavedMac(identity: identity, name: peer.remoteName, relay: initialRelay ?? savedMacs.first(where: { $0.identity == identity })?.relay)
        remember(mac)
        if let hostID, hostID != mac.id, draft.sourceJobID != nil { draft = GenerationDraft(); reference = nil }
        hostID = mac.id; hostName = mac.name
        UserDefaults.standard.set(mac.id, forKey: "lastWorkspaceHost")
        UserDefaults.standard.set(mac.name, forKey: "lastWorkspaceName")
        jobs = files.load([MobileJob].self, name: "jobs.json", hostID: mac.id) ?? []
        let removed = Set(files.load([UUID].self, name: "removed-jobs.json", hostID: mac.id) ?? [])
        jobs.removeAll { removed.contains($0.id) }
        restoreUnreadResults(hostID: mac.id)
        automaticRetryAfter.removeAll()
        models = []; error = nil; notice = nil
        Task { await refresh() }; startPolling()
    }
    private func remember(_ mac: SavedMac) {
        selectedMac = mac
        #if DEBUG
        guard independentReview else { return }
        do { try destinations.save(mac); reloadMacs() }
        catch { self.error = "Couldn’t save this Mac securely. \(error.localizedDescription)" }
        #endif
    }
    private func disconnected() {
        sessionID = UUID(); refreshID = nil; connection.disconnected(); operationID = nil
        authorized = false; busy = false; transferProgress = nil; activity = ""
        macLibraryAvailable = false; macLibraryOffset = nil; macLibraryLoaded = false
        if wantsConnection && foreground { scheduleRetry() }
    }
    private func scheduleRetry() {
        guard retryTask == nil, wantsConnection, foreground, selectedMac != nil else { return }
        retryCount = min(retryCount + 1, 5)
        let attempt = retryCount
        retryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Double(min(30, 1 << attempt)))) } catch { return }
            guard let self else { return }; self.retryTask = nil
            guard self.wantsConnection, self.foreground, !self.connected, let mac = self.selectedMac else { return }
            self.reloadMacs()
            guard let current = self.savedMacs.first(where: { $0.id == mac.id }) else {
                self.wantsConnection = false; self.selectedMac = nil
                return
            }
            self.connector.cancel()
            self.attemptConnection(current)
        }
    }
    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                guard let self, self.foreground else { return }
                if self.connected && !self.busy { await self.refresh() }
            }
        }
    }
    private func begin(_ label: String) -> (UUID, UUID)? {
        guard !busy, connected else { return nil }
        mutationRevision += 1
        let id = UUID(); operationID = id; busy = true; activity = label; transferProgress = nil
        return (id, sessionID)
    }
    private func end(_ id: UUID) {
        guard operationID == id else { return }
        operationID = nil; busy = false; transferProgress = nil; activity = ""
    }
    private func requireSession(_ value: UUID) throws {
        guard sessionID == value, connected else { throw ReachServiceConnection.Failure.disconnected }
    }
    private func saveJobs() throws {
        guard let hostID else { throw WorkspaceError.message("Connect to your Mac first.") }
        try files.save(jobs, name: "jobs.json", hostID: hostID)
    }
    private func setUnreadResults(_ ids: Set<UUID>) {
        guard unreadResultIDs != ids else { return }
        unreadResultIDs = ids
        if let hostID { try? files.save(Array(ids), name: "unread-results.json", hostID: hostID) }
    }
    private func restoreUnreadResults(hostID: String) {
        let saved = Set(files.load([UUID].self, name: "unread-results.json", hostID: hostID) ?? [])
        let available = Set(jobs.filter(\.hasResult).map(\.id))
        unreadResultIDs = saved
        setUnreadResults(selectedTab == 2 ? [] : saved.intersection(available))
    }
    private func markCompletedResults(previous: [MobileJob]) {
        guard selectedTab != 2 else { return }
        let knownResults = Set(previous.filter(\.hasResult).map(\.id))
        let newResults = jobs.filter { $0.hasResult && $0.macLibraryItem != true && !knownResults.contains($0.id) }
        setUnreadResults(unreadResultIDs.union(newResults.map(\.id)))
    }
    private func update(_ status: ReachRemoteJob, confirmed: Bool = true) throws {
        let previous = jobs
        if let index = jobs.firstIndex(where: { $0.id == status.id }) { jobs[index].status = status; jobs[index].confirmed = confirmed }
        try saveJobs()
        markCompletedResults(previous: previous)
    }
    func refresh(includeCatalog: Bool = false) async {
        // Routine reads must not disable actions or insert transfer UI. Fence reads
        // against mutations so an older poll cannot overwrite a submit/cancel result.
        guard connected, !busy, refreshID == nil else { return }
        let id = UUID(), session = sessionID, revision = mutationRevision
        refreshID = id
        defer { if refreshID == id { refreshID = nil } }
        do {
            let access = try await connection.access(); try requireSession(session)
            let permitted = Set(access.scopes).isSuperset(of: ReachServiceScope.allCases)
            if authorized != permitted { authorized = permitted }
            let share = permitted && access.macLibraryAvailable == true
            if macLibraryAvailable != share {
                macLibraryAvailable = share; macLibraryOffset = nil; macLibraryLoaded = false
                if !share, let hostID {
                    jobs.removeAll { job in
                        guard job.macLibraryItem == true else { return false }
                        return files.output(hostID: hostID, job: job).map { !FileManager.default.fileExists(atPath: $0.path) } ?? true
                    }
                    try saveJobs()
                }
            }
            guard authorized else { return }
            if includeCatalog || models.isEmpty {
                let catalog = try await connection.request("models", ReachServiceAccess(scopes: []), as: [ReachRemoteModel].self)
                try requireSession(session); models = catalog
                #if DEBUG
                if CommandLine.arguments.contains("--integration-review"), draft.modelID.isEmpty, let sdxl = models.first(where: { $0.id == "sdxl" }) { draft.apply(sdxl) }
                #endif
                if !models.contains(where: { $0.id == draft.modelID }), let model = models.first { draft.apply(model) }
            }
            let summaries = try await connection.request("jobs", ReachServiceAccess(scopes: []), as: [ReachRemoteJobSummary].self)
            try requireSession(session)
            guard revision == mutationRevision, !busy else { return }
            let listed = Set(summaries.map(\.id))
            let older = jobs.filter { $0.active && $0.confirmed && !listed.contains($0.id) }
            var olderStatus: ReachRemoteJob?
            if !older.isEmpty {
                let record = older[olderPollIndex % older.count]
                olderPollIndex = (olderPollIndex + 1) % older.count
                olderStatus = try? await connection.request("status", ReachJobID(record.id), as: ReachRemoteJob.self)
                try requireSession(session)
                guard revision == mutationRevision, !busy else { return }
            }
            let removed = Set(files.load([UUID].self, name: "removed-jobs.json", hostID: hostID ?? "") ?? [])
            var refreshed = jobs
            if let olderStatus, let index = refreshed.firstIndex(where: { $0.id == olderStatus.id }) {
                refreshed[index].status = olderStatus
            }
            for summary in summaries where !removed.contains(summary.id) {
                if let index = refreshed.firstIndex(where: { $0.id == summary.id }) {
                    refreshed[index].status = summary.job; refreshed[index].confirmed = summary.job.state != "Pending"
                } else {
                    refreshed.append(MobileJob(request: summary.request, status: summary.job, createdAt: Date(), confirmed: summary.job.state != "Pending"))
                }
            }
            // Local intent may exist even if the host never received the submission.
            // Leave it recoverable rather than silently replaying a mutation.
            refreshed.sort { $0.createdAt > $1.createdAt }
            let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
            if try encoder.encode(refreshed) != encoder.encode(jobs) {
                let previous = jobs
                jobs = refreshed
                try saveJobs()
                markCompletedResults(previous: previous)
            }
            refreshID = nil
            await downloadNextResult()
        } catch {
            if session == sessionID, revision == mutationRevision { self.error = error.localizedDescription }
        }
    }

    func browseMacLibrary(loadMore: Bool = false) async {
        let initialSession = sessionID
        while refreshID != nil && initialSession == sessionID {
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
        }
        guard sessionID == initialSession, authorized, macLibraryAvailable, let hostID,
              let offset = loadMore ? macLibraryOffset : 0,
              let (id, session) = begin("Loading Mac library") else { return }
        defer { end(id) }
        do {
            let page = try await connection.request("macLibrary", ReachMacLibraryPageRequest(offset: offset), as: ReachMacLibraryPage.self)
            try requireSession(session)
            let removed = Set(files.load([UUID].self, name: "removed-jobs.json", hostID: hostID) ?? [])
            let known = Set(jobs.map(\.id))
            if !loadMore {
                let keep = Set(page.results.map(\.id))
                let expired = Set(jobs.filter { $0.macLibraryItem == true && !keep.contains($0.id) && localURL($0) == nil }.map(\.id))
                jobs.removeAll { expired.contains($0.id) }
            }
            for (index, result) in page.results.enumerated() where !removed.contains(result.id) && !known.contains(result.id) {
                jobs.append(MobileJob(request: result.request, status: result.job,
                    createdAt: .distantPast.addingTimeInterval(-Double(offset + index)), confirmed: true, macLibraryItem: true))
            }
            macLibraryOffset = page.nextOffset; macLibraryLoaded = true
            try saveJobs()
        } catch {
            if session == sessionID { self.error = error.localizedDescription }
        }
    }

    private func downloadNextResult() async {
        guard foreground, connected, authorized, !busy,
              let record = completedJobs.last(where: {
                  $0.startedOnThisDevice == true && localURL($0) == nil &&
                  (automaticRetryAfter[$0.id] ?? .distantPast) <= Date()
              }) else { return }
        let session = sessionID
        let output = await download(record, automatically: true)
        guard session == sessionID else { return }
        automaticRetryAfter[record.id] = output == nil ? Date().addingTimeInterval(60) : nil
    }

    func generate() async {
        guard canGenerate, let hostID else { return }
        do {
            if let source = draft.sourceJobID,
               !jobs.contains(where: { $0.id == source && $0.hasResult && $0.isVideo }) {
                throw WorkspaceError.message("This source video is no longer available on the connected Mac.")
            }
            if model?.supportsVideoInputs != true && (draft.endImageID != nil || !(draft.videoFrames ?? []).isEmpty || draft.generateAudio == false || (draft.cameraMotion ?? "none") != "none") {
                throw WorkspaceError.message("Update Stud0Gen and Reach on your Mac to use advanced video inputs.")
            }
            let data = draft.sourceJobID == nil ? reference : nil
            var request = try draft.request(referenceID: data == nil ? nil : UUID())
            if draft.modelID == "ltx25-fast", draft.sourceJobID == nil, model?.supportsVideoInputs == true {
                let frames = draft.videoFrames ?? []
                guard frames.count <= 10, Set(frames.map(\.frameIndex)).count == frames.count,
                      frames.allSatisfy({ (0..<draft.frames).contains($0.frameIndex) && $0.strength.isFinite && (0...1).contains($0.strength) }),
                      frames.isEmpty || (data == nil && draft.endImageID == nil),
                      draft.endImageID == nil || data != nil else { throw WorkspaceError.message("Use start/end images or up to ten distinct timed keyframes within the clip.") }
                var inputs = ReachVideoInputs(audio: draft.generateAudio ?? true)
                inputs.cameraMotion = draft.cameraMotion
                if let end = draft.endImageID {
                    let id = UUID(); inputs.endReferenceID = id
                    try files.write(Data(contentsOf: videoImageURL(end)), to: files.reference(hostID: hostID, id: id))
                }
                for frame in frames {
                    let id = UUID()
                    inputs.keyframes.append(ReachVideoFrame(referenceID: id, frameIndex: frame.frameIndex, strength: frame.strength))
                    try files.write(Data(contentsOf: videoImageURL(frame.id)), to: files.reference(hostID: hostID, id: id))
                }
                request.videoInputs = inputs
            }
            if let data { try files.write(data, to: files.reference(hostID: hostID, id: request.id)) }
            let record = MobileJob(request: request, status: ReachRemoteJob(id: request.id, state: "Pending", detail: "Submission not yet confirmed. Resume this request if the connection is interrupted."), createdAt: Date(), confirmed: false, startedOnThisDevice: true)
            jobs.insert(record, at: 0)
            do { try saveJobs() } catch { jobs.removeAll { $0.id == record.id }; throw error }
            selectedTab = 1
            await submit(record)
        } catch { self.error = error.localizedDescription }
    }
    func submit(_ record: MobileJob) async {
        guard authorized, let hostID, let (id, session) = begin("Sending to your Mac") else { return }; defer { end(id) }
        do {
            let existing = try? await connection.request("status", ReachJobID(record.id), as: ReachRemoteJob.self)
            try requireSession(session)
            if let existing, existing.state != "Pending" { try update(existing); return }
            if let referenceID = record.request.referenceID {
                let bytes = try Data(contentsOf: files.reference(hostID: hostID, id: record.id))
                try await transfers.uploadReference(id: referenceID, png: bytes) { [weak self] sent, total in
                    guard self?.sessionID == session else { return }
                    self?.activity = "Sending reference"; self?.transferProgress = Double(sent) / Double(max(1, total))
                }
                try requireSession(session)
            }
            for referenceID in record.request.videoInputs?.referenceIDs ?? [] {
                let bytes = try Data(contentsOf: files.reference(hostID: hostID, id: referenceID))
                try await transfers.uploadReference(id: referenceID, png: bytes) { [weak self] sent, total in
                    guard self?.sessionID == session else { return }
                    self?.activity = "Sending video images"; self?.transferProgress = Double(sent) / Double(max(1, total))
                }
                try requireSession(session)
            }
            let operation = record.request.sourceJobID == nil ? "submit" : "extend"
            let status = try await connection.request(operation, record.request, as: ReachRemoteJob.self)
            try requireSession(session); try update(status)
            notice = "Generation continues on your Mac when you leave the app."
        } catch { if session == sessionID { self.error = error.localizedDescription } }
    }
    func stopRetrying(_ record: MobileJob) {
        guard !record.confirmed else { return }
        do {
            try update(ReachRemoteJob(id: record.id, state: "Interrupted", detail: "You stopped retrying this request. Its outcome on the Mac is unknown. Reconnect and refresh before starting the same idea again."))
        } catch { self.error = error.localizedDescription }
    }
    func cancel(_ record: MobileJob) async {
        guard authorized, let (id, session) = begin("Cancelling job") else { return }; defer { end(id) }
        do {
            let status = try await connection.request("cancel", ReachJobID(record.id), as: ReachRemoteJob.self)
            try requireSession(session); try update(status)
        } catch { if session == sessionID { self.error = error.localizedDescription } }
    }
    /// Removes this phone's history and copies. The Mac retains its original result.
    func remove(_ record: MobileJob) async {
        guard !busy, let hostID else { return }
        let removalSession = sessionID
        if record.active || !record.confirmed {
            guard connected, authorized else {
                error = "Reconnect to cancel this request before removing it."; return
            }
            await cancel(record)
            guard sessionID == removalSession, self.hostID == hostID else { return }
            guard let current = jobs.first(where: { $0.id == record.id }), current.confirmed, !current.active else {
                error = "Wait for your Mac to confirm cancellation before removing this request."; return
            }
        }
        // No suspension after this point: a poll cannot race the durable removal.
        mutationRevision += 1
        do {
            var removed = Set(files.load([UUID].self, name: "removed-jobs.json", hostID: hostID) ?? [])
            removed.insert(record.id)
            try files.removeCopies(hostID: hostID, job: record)
            try files.save(Array(removed), name: "removed-jobs.json", hostID: hostID)
            jobs.removeAll { $0.id == record.id }
            setUnreadResults(unreadResultIDs.subtracting([record.id]))
            try saveJobs()
            notice = "Removed from this device. Originals stay on your Mac."
        } catch { self.error = error.localizedDescription }
    }
    func referenceURL(_ record: MobileJob) -> URL? {
        guard let hostID, record.request.referenceID != nil else { return nil }
        let url = files.reference(hostID: hostID, id: record.id)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    func localURL(_ record: MobileJob) -> URL? {
        guard let hostID, let url = files.output(hostID: hostID, job: record), FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
    @discardableResult func download(_ record: MobileJob, automatically: Bool = false) async -> URL? {
        if let local = localURL(record) { return local }
        let initialSession = sessionID
        while refreshID != nil && initialSession == sessionID {
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return nil }
        }
        guard sessionID == initialSession, completedJobs.contains(where: { $0.id == record.id }) else { return nil }
        guard authorized, let hostID, let url = files.output(hostID: hostID, job: record), let (id, session) = begin("Saving to this device") else { return nil }; defer { end(id) }
        do {
            let output = try await transfers.downloadResult(id: record.id, to: url) { [weak self] sent, total in
                guard self?.sessionID == session else { return }
                self?.transferProgress = Double(sent) / Double(max(1, total))
            }
            try requireSession(session)
            objectWillChange.send(); notice = "Saved on this device. The original stays on your Mac."
            return output
        } catch {
            if session == sessionID {
                if automatically { notice = "Automatic download will retry. You can also download this result from Library." }
                else { self.error = error.localizedDescription }
            }
            return nil
        }
    }
    var canExtendVideo: Bool { connected && authorized && models.contains { $0.id == GenerationPresets.ltx25 && $0.supportsExtension == true } }
    func extend(_ record: MobileJob) {
        guard canExtendVideo, record.hasResult, record.isVideo,
              let model = models.first(where: { $0.id == GenerationPresets.ltx25 }) else { return }
        var value = GenerationDraft()
        value.apply(model)
        value.sourceJobID = record.id
        value.extendSeconds = 10
        value.sourceFPS = record.request.sourceJobID == nil
            ? GenerationPresets.frameRate(record.request.modelID) : nil
        value.prompt = record.request.prompt
        draft = value; reference = nil; selectedTab = 0
    }
    func reuse(_ record: MobileJob) {
        var value = GenerationDraft()
        if let model = models.first(where: { $0.id == record.request.modelID }) { value.apply(model) }
        value.modelID = record.request.modelID; value.kind = record.isVideo ? "video" : "image"
        value.prompt = record.request.prompt; value.negativePrompt = record.request.negativePrompt
        value.width = record.request.width ?? value.width; value.height = record.request.height ?? value.height
        value.frames = record.request.frames ?? value.frames; value.steps = record.request.steps ?? value.steps
        value.guidance = record.request.guidance ?? value.guidance; value.seed = record.request.seed.map(String.init) ?? ""
        if let inputs = record.request.videoInputs, let hostID {
            value.generateAudio = inputs.audio
            value.cameraMotion = inputs.cameraMotion
            if let end = inputs.endReferenceID, let png = try? Data(contentsOf: files.reference(hostID: hostID, id: end)) {
                let id = UUID()
                if (try? files.write(png, to: videoImageURL(id))) != nil { value.endImageID = id }
            }
            value.videoFrames = inputs.keyframes.compactMap { frame in
                guard let png = try? Data(contentsOf: files.reference(hostID: hostID, id: frame.referenceID)) else { return nil }
                let restored = DraftVideoFrame(frameIndex: frame.frameIndex, strength: frame.strength)
                guard (try? files.write(png, to: videoImageURL(restored.id))) != nil else { return nil }
                return restored
            }
            if value.videoFrames?.count != inputs.keyframes.count || (inputs.endReferenceID != nil && value.endImageID == nil) {
                error = "Some video images are no longer saved on this device. Add them again before generating."
            }
        }
        let savedReference = referenceURL(record).flatMap { try? Data(contentsOf: $0) }
        draft = value; reference = savedReference; selectedTab = 0
        if savedReference != nil { notice = "Settings and reference image copied." }
        else if record.request.referenceID != nil { notice = "Settings copied. The original reference is no longer saved on this device." }
        else { notice = "Settings copied." }
    }
    func videoImageURL(_ id: UUID) -> URL { files.root.appendingPathComponent("video-draft-\(id.uuidString).png") }

    func setReference(_ data: Data) throws {
        guard draft.sourceJobID == nil else { return }
        guard data.count <= 20 * 1024 * 1024 else { throw WorkspaceError.message("Choose a reference under 20 MB.") }
        guard let image = UIImage(data: data) else { throw WorkspaceError.message("Choose a readable image.") }
        let scale = min(1, 2048 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let png = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.pngData()
        guard let png, png.count <= ReachServiceTransfers.maximumReferenceBytes else { throw WorkspaceError.message("The reference is too large. Choose an image under 20 MB.") }
        reference = png
    }
}
