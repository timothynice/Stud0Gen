import Foundation
import H3Core

/// Same-user, private-file automation bridge. Jobs execute through the same Studio path as the UI.
extension Studio {
    func startAgentControl() {
        guard libraryHealthy else { return }
        do { try ControlStore(root: library.root).prepare() }
        catch { self.error = "Agent controls are unavailable: \(error.localizedDescription)"; return }
        controlTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollAgentControl() }
        }
        pollAgentControl()
    }

    func pollAgentControl() {
        guard libraryHealthy else { return }
        let store = ControlStore(root: library.root)
        try? store.writeHeartbeat(engineAvailable: engineAvailable)
        if let active { try? store.writeStatus(ControlStatus(generation: active)) }
        guard let files = try? store.pendingRequestFiles() else { return }
        var queued: [(URL, ControlRequest)] = []
        // Read cancellation requests even when more than 200 generations are waiting.
        for file in files {
            do {
                let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 64 * 1024 else { throw H3Error.invalid("Control requests must be smaller than 64 KiB.") }
                let request = try store.readRequest(at: file)
                guard file.deletingPathExtension().lastPathComponent.uppercased() == request.id.uuidString else { throw H3Error.invalid("Request filename and id do not match.") }
                try request.validate()
                if request.action == .cancel {
                    let target = request.targetID!
                    if target == activeID { cancel() }
                    else if FileManager.default.fileExists(atPath: store.requestURL(id: target).path) {
                        try store.removeRequest(id: target)
                        try store.writeStatus(ControlStatus(id: target, state: "Cancelled", detail: "Cancelled before generation started"))
                    } else if try store.status(id: target) == nil { throw H3Error.invalid("No job exists with that id.") }
                    try store.writeStatus(ControlStatus(id: request.id, state: "Completed", detail: "Cancellation request handled"))
                    try store.removeRequest(id: request.id)
                } else if queued.count < 200 { queued.append((file, request)) }
            } catch {
                if let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) {
                    try? store.writeStatus(ControlStatus(id: id, state: "Rejected", detail: error.localizedDescription))
                }
                try? FileManager.default.removeItem(at: file)
            }
        }
        for (position, pair) in queued.enumerated() {
            let (file, request) = pair
            // A cancellation earlier in this pass may already have removed this request.
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            if let previous = items.first(where: { $0.id == request.id }) {
                try? store.writeStatus(ControlStatus(generation: previous))
                try? store.removeRequest(id: request.id)
                continue
            }
            // Cancelled/rejected requests may never have entered generation history.
            // Preserve their terminal receipt when a transport retries the same UUID.
            if let previous = try? store.status(id: request.id), previous.isTerminal {
                try? store.removeRequest(id: request.id)
                continue
            }
            try? store.writeStatus(ControlStatus(id: request.id, state: "Queued", detail: "Waiting for local engine", modelID: request.modelID, queuePosition: position + 1))
            guard !busy, !downloading, !checking else { continue }
            do {
                let job = try request.generation()
                error = nil
                start(requested: job)
                if let started = items.first(where: { $0.id == request.id }) {
                    try store.writeStatus(ControlStatus(generation: started))
                } else {
                    try store.writeStatus(ControlStatus(id: request.id, state: "Rejected", detail: error ?? "Generation could not start", modelID: request.modelID))
                }
            } catch {
                try? store.writeStatus(ControlStatus(id: request.id, state: "Rejected", detail: error.localizedDescription, modelID: request.modelID))
            }
            try? store.removeRequest(id: request.id)
        }
    }
}
