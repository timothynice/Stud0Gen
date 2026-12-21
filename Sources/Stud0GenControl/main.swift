import Foundation
import Darwin
import H3Core

let help = """
Stud0Gen local control — JSON in, JSON out.

stud0gen models
stud0gen generate --request FILE [--wait] [--timeout SECONDS]
stud0gen status ID
stud0gen wait ID [--timeout SECONDS]
stud0gen cancel ID
stud0gen doctor
stud0gen schema

All commands accept --library PATH. Default: ~/Library/Application Support/Stud0Gen.
A request can be as small as {"modelID":"sdxl","prompt":"A red teapot"}.
Use `schema` for all fields. Generation stays in the native app's library.
Exit codes: 0 success, 1 invalid request/failure, 2 wait timed out (job continues).
"""

func emit<T: Encodable>(_ value: T) throws {
    let bytes = try ControlStore.encoder.encode(value)
    FileHandle.standardOutput.write(bytes); FileHandle.standardOutput.write(Data("\n".utf8))
}
func takeOption(_ option: String, from args: inout [String]) throws -> String? {
    guard let i = args.firstIndex(of: option) else { return nil }
    guard i + 1 < args.count, !args[i + 1].hasPrefix("--") else { throw H3Error.invalid("\(option) requires a value.") }
    let value = args[i + 1]; args.removeSubrange(i...i+1); return value
}
func takeFlag(_ flag: String, from args: inout [String]) -> Bool {
    guard let i = args.firstIndex(of: flag) else { return false }; args.remove(at: i); return true
}
func requestID(_ text: String?) throws -> UUID {
    guard let text, let id = UUID(uuidString: text) else { throw H3Error.invalid("Supply a valid job UUID.") }; return id
}
func waitFor(_ id: UUID, store: ControlStore, timeout: Double) throws -> Int32 {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if let status = try store.status(id: id), status.isTerminal {
            try emit(status); return status.state == "Completed" || status.state == "Imported" ? 0 : 1
        }
        Thread.sleep(forTimeInterval: 0.5)
    }
    if let status = try store.status(id: id) { try emit(status) }
    else { try emit(ControlStatus(id: id, state: "Unknown", detail: "No job or request with this ID was found.")) }
    FileHandle.standardError.write(Data("Timed out waiting. The job has not been cancelled.\n".utf8)); return 2
}
func launchApp(store: ControlStore, isDefaultLibrary: Bool) throws {
    if store.controlReady { return }
    if !store.appRunning {
        guard isDefaultLibrary else { throw H3Error.invalid("No app is running for this custom library. Launch Stud0Gen with STUD0GEN_LIBRARY set to this path first.") }
        let task = Process(); task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-g", "-a", "Stud0Gen"]
        task.standardOutput = FileHandle.nullDevice; task.standardError = FileHandle.nullDevice
        try task.run(); task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw H3Error.invalid("Could not open Stud0Gen. Install or launch Stud0Gen.app first.") }
    }
    let deadline = Date().addingTimeInterval(10)
    while Date() < deadline {
        if store.controlReady { return }
        Thread.sleep(forTimeInterval: 0.25)
    }
    throw H3Error.invalid("Stud0Gen control is not ready. Quit older app versions and launch the updated Stud0Gen app for this library.")
}

func run() throws -> Int32 {
    var args = Array(CommandLine.arguments.dropFirst())
    let libraryOption = try takeOption("--library", from: &args)
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Stud0Gen")
    let root = libraryOption.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL } ?? support
    ModelCatalog.customModels = try ImportedModelStore(root: root).load()
    let store = ControlStore(root: root)
    let command = args.isEmpty ? "help" : args.removeFirst()
    if command == "help" || command == "--help" || command == "-h" { print(help); return 0 }
    if command == "models" {
        guard args.isEmpty else { throw H3Error.invalid("Unexpected arguments.") }
        let models = ModelCatalog.all.filter { $0.backend != .ltxDesktop || LTXInstallation.isReady }
        var objects = try JSONSerialization.jsonObject(with: ControlStore.encoder.encode(models)) as! [[String: Any]]
        for index in objects.indices { objects[index]["supportsVideoInputs"] = models[index].supportsVideoInputs }
        print(String(data: try JSONSerialization.data(withJSONObject: objects, options: [.prettyPrinted, .sortedKeys]), encoding: .utf8)!); return 0
    }
    if command == "schema" {
        guard args.isEmpty else { throw H3Error.invalid("Unexpected arguments.") }
        let schema: [String: Any] = [
            "$schema": "https://json-schema.org/draft/2020-12/schema", "title": "Stud0Gen generation request", "type": "object", "additionalProperties": false,
            "required": ["modelID", "prompt"], "properties": [
                "id": ["type": "string", "format": "uuid", "description": "Optional request/job UUID. Generated when absent."],
                "action": ["const": "generate"], "modelID": ["type": "string", "enum": ModelCatalog.all.map(\.id)],
                "prompt": ["type": "string", "minLength": 1], "negativePrompt": ["type": "string"],
                "width": ["type": "integer", "minimum": 128, "maximum": 2048, "multipleOf": 32, "description": "H3 multiples of 32; other engines require multiples of 64."],
                "height": ["type": "integer", "minimum": 128, "maximum": 2048, "multipleOf": 32, "description": "H3 multiples of 32; other engines require multiples of 64."],
                "frames": ["type": "integer", "description": "Defaults per model. LTX 2.3: 8n+1; Wan: 4n+1, 9–257. LTX 2.5 uses its duration presets. H3: 22, 56, or 124."],
                "videoInputs": ["type": "object", "description": "LTX 2.5: endImage path, keyframes [{imagePath, frameIndex, strength}], audio boolean. Up to ten keyframes instead of start/end images."],
                "inputVideo": ["type": "string", "description": "Absolute source MP4 or MOV path for LTX 2.5 extension."],
                "extendSeconds": ["type": "integer", "enum": [4, 6, 8, 10, 12]],
                "steps": ["type": "integer", "minimum": 1, "maximum": 100],
                "guidance": ["type": "number", "minimum": 0, "maximum": 30],
                "seed": ["type": "integer", "minimum": 0, "maximum": 4294967295],
                "inputImage": ["type": "string", "description": "Absolute path to a local reference image, for supported models."],
                "mode": ["type": "string", "enum": ["Fast · 4 steps", "Base · 49 steps"], "description": "H3 only."]
            ], "examples": [["modelID": "ernie-turbo", "prompt": "A red ceramic teapot in soft daylight", "seed": 42]]
        ]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: schema, options: [.prettyPrinted, .sortedKeys])); print(""); return 0
    }
    if command == "doctor" {
        guard args.isEmpty else { throw H3Error.invalid("Unexpected arguments.") }
        struct Doctor: Encodable { let library: String; let appRunning: Bool; let controlReady: Bool; let engineAvailable: Bool?; let pendingRequests: Int; let transport: String; let schemaVersion: Int; let hint: String }
        try emit(Doctor(library: root.path, appRunning: store.appRunning, controlReady: store.controlReady, engineAvailable: store.health?.isFresh == true ? store.health?.engineAvailable : nil, pendingRequests: try store.pendingRequestFiles().count, transport: "private local filesystem", schemaVersion: 1, hint: "Use stud0gen models and stud0gen schema; install local engine through app setup.")); return 0
    }
    if command == "status" {
        guard args.count == 1 else { throw H3Error.invalid("Usage: stud0gen status ID") }
        let id = try requestID(args.first)
        guard let status = try store.status(id: id) else { throw H3Error.invalid("No job with this ID exists in this library.") }
        try emit(status); return 0
    }
    if command == "wait" || command == "generate" {
        let timeoutText = try takeOption("--timeout", from: &args) ?? "3600"
        guard let timeout = Double(timeoutText), timeout.isFinite, timeout > 0 else { throw H3Error.invalid("Timeout must be a positive number of seconds.") }
        if command == "wait" {
            guard args.count == 1 else { throw H3Error.invalid("Usage: stud0gen wait ID [--timeout SECONDS]") }
            return try waitFor(requestID(args.first), store: store, timeout: timeout)
        }
        let wait = takeFlag("--wait", from: &args)
        guard let path = try takeOption("--request", from: &args), args.isEmpty else { throw H3Error.invalid("Usage: stud0gen generate --request FILE [--wait] [--timeout SECONDS]") }
        let bytes = path == "-" ? FileHandle.standardInput.readDataToEndOfFile() : try Data(contentsOf: URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
        let request = try ControlStore.decoder.decode(ControlRequest.self, from: bytes)
        guard request.action == .generate else { throw H3Error.invalid("Use stud0gen cancel ID for cancellation.") }
        try request.validate()
        if try store.status(id: request.id) != nil { throw H3Error.invalid("This request ID already exists. Omit id for a new generation.") }
        try launchApp(store: store, isDefaultLibrary: root.standardizedFileURL == support.standardizedFileURL)
        try store.writeRequest(request)
        if wait { return try waitFor(request.id, store: store, timeout: timeout) }
        try emit(ControlStatus(id: request.id, state: "Queued", detail: "Submitted to Stud0Gen", modelID: request.modelID)); return 0
    }
    if command == "cancel" {
        guard args.count == 1 else { throw H3Error.invalid("Usage: stud0gen cancel ID") }
        let id = try requestID(args.first)
        guard let status = try store.status(id: id) else { throw H3Error.invalid("No job with this ID exists in this library.") }
        if status.isTerminal { try emit(status); return 0 }
        try launchApp(store: store, isDefaultLibrary: root.standardizedFileURL == support.standardizedFileURL)
        let request = ControlRequest(action: .cancel, targetID: id)
        try store.writeRequest(request)
        try emit(ControlStatus(id: id, state: "Cancellation requested", detail: "Cancellation will be handled by Stud0Gen.")); return 0
    }
    throw H3Error.invalid("Unknown command '\(command)'. Run stud0gen help.")
}
do { exit(try run()) }
catch {
    struct Failure: Encodable { let error: String }
    let data = (try? ControlStore.encoder.encode(Failure(error: error.localizedDescription))) ?? Data("{\"error\":\"Command failed\"}".utf8)
    FileHandle.standardError.write(data); FileHandle.standardError.write(Data("\n".utf8)); exit(1)
}
