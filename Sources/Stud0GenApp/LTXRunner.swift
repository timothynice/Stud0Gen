import Foundation
import H3Core

enum LTXRunner {
    static func makeProcess(job: Generation, resources: URL) throws -> Process {
        guard LTXInstallation.isReady else { throw H3Error.invalid("Set up the local LTX 2.5 engine and its weights on your Mac first.") }
        let folder = URL(fileURLWithPath: job.output).deletingLastPathComponent()
        let request = folder.appendingPathComponent("ltx-request.json")
        let resolution = max(job.width, job.height) == 1280 ? "720p" : "540p"
        var parameters: [String: Any] = [
            "output": job.output, "seconds": (job.frames - 1) / job.fps, "prompt": job.prompt,
            "negativePrompt": job.negativePrompt, "seed": job.seed, "resolution": resolution, "aspect": job.width < job.height ? "9:16" : "16:9"
        ]
        if !job.inputImage.isEmpty { parameters["inputImage"] = job.inputImage }
        if let inputs = job.videoInputs {
            parameters["audio"] = inputs.audio
            parameters["cameraMotion"] = inputs.cameraMotion ?? "none"
            parameters["lastImagePath"] = inputs.endImage
            parameters["keyframes"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(inputs.keyframes))
        }
        if let path = job.inputVideo, let seconds = job.extendSeconds {
            parameters["inputVideo"] = path; parameters["extendSeconds"] = seconds
        }
        try JSONSerialization.data(withJSONObject: parameters).write(to: request, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: request.path)
        let task = Process()
        task.executableURL = LTXInstallation.python
        task.arguments = ["-I", "-u", resources.appendingPathComponent("ltx-job.py").path,
                          LTXInstallation.backend.path, LTXInstallation.models.path, request.path]
        let toolPaths = [LTXInstallation.python.deletingLastPathComponent().path,
                         resources.appendingPathComponent("bin").path, "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        var environment: [String: String] = ["PATH": toolPaths.joined(separator: ":"),
            "HOME": NSHomeDirectory(), "TMPDIR": folder.path,
            "TORCH_EXTENSIONS_DIR": LTXInstallation.root.appendingPathComponent("torch-extensions").path]
        if let value = ProcessInfo.processInfo.environment["LANG"] { environment["LANG"] = value }
        task.environment = environment
        return task
    }
}
