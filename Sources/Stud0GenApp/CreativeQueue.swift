import Foundation
import H3Core

extension Studio {
    /// UI batches use the same durable queue as agent requests.
    @discardableResult func enqueueGenerations(_ jobs: [Generation]) -> Bool {
        guard libraryHealthy, !jobs.isEmpty else { return false }
        let store = ControlStore(root: library.root)
        var written: [UUID] = []
        do {
            for job in jobs {
                try job.validate()
                guard let choice = ModelCatalog.model(id: job.modelID), modelStatus(choice) == "Installed" else {
                    throw H3Error.invalid("Install all required model files before queueing this batch.")
                }
                guard choice.backend == .h3 || engineAvailable else { throw H3Error.invalid("Install the local inference engine in Model setup.") }
            }
            try store.prepare()
            for job in jobs {
                let request = ControlRequest(id: job.id, modelID: job.modelID, prompt: job.prompt, negativePrompt: job.negativePrompt, width: job.width, height: job.height, frames: job.frames, steps: job.steps, guidance: job.guidance, seed: job.seed, inputImage: job.inputImage.isEmpty ? nil : job.inputImage, inputVideo: job.inputVideo, videoInputs: job.videoInputs, extendSeconds: job.extendSeconds, mode: job.mode)
                try store.writeRequest(request)
                written.append(job.id)
            }
            pollAgentControl()
            return true
        } catch {
            for id in written { try? store.removeRequest(id: id) }
            self.error = error.localizedDescription
            return false
        }
    }
}
