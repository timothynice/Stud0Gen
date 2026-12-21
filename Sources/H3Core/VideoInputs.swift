import Foundation

/// Inputs supported by the local LTX Fast pipeline. Keyframes are temporal anchors,
/// not independent subject/style references.
public struct VideoKeyframe: Codable, Equatable, Identifiable {
    public var id: String { imagePath }
    public var imagePath: String
    public var frameIndex: Int
    public var strength: Double
    public init(imagePath: String, frameIndex: Int, strength: Double = 1) {
        self.imagePath = imagePath; self.frameIndex = frameIndex; self.strength = strength
    }
}
public struct VideoInputs: Codable, Equatable {
    public static let cameraMotions = ["none", "dolly_in", "dolly_out", "dolly_left", "dolly_right", "jib_up", "jib_down", "static", "focus_shift"]
    public var cameraMotion: String?
    public var endImage: String?
    public var keyframes: [VideoKeyframe]
    public var audio: Bool
    public init(endImage: String? = nil, keyframes: [VideoKeyframe] = [], audio: Bool = true) {
        self.endImage = endImage; self.keyframes = keyframes; self.audio = audio
    }
    private enum CodingKeys: String, CodingKey { case endImage, keyframes, audio, cameraMotion }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        endImage = try c.decodeIfPresent(String.self, forKey: .endImage)
        keyframes = try c.decodeIfPresent([VideoKeyframe].self, forKey: .keyframes) ?? []
        audio = try c.decodeIfPresent(Bool.self, forKey: .audio) ?? true
        cameraMotion = try c.decodeIfPresent(String.self, forKey: .cameraMotion)
    }
    public func validate(startImage: String, frames: Int, extending: Bool) throws {
        guard frames > 0 else { throw H3Error.invalid("Choose a positive clip duration.") }
        guard Self.cameraMotions.contains(cameraMotion ?? "none") else { throw H3Error.invalid("Choose a supported camera motion.") }
        guard !extending else { throw H3Error.invalid("Video extension cannot be combined with frame inputs or audio settings.") }
        guard keyframes.count <= 10, Set(keyframes.map(\.frameIndex)).count == keyframes.count else { throw H3Error.invalid("Use up to ten keyframes at distinct frame positions.") }
        guard keyframes.isEmpty || (startImage.isEmpty && endImage == nil) else { throw H3Error.invalid("Choose start/end images or timed keyframes, not both.") }
        if endImage != nil && startImage.isEmpty { throw H3Error.invalid("An end image requires a start image.") }
        for frame in keyframes {
            guard (0..<frames).contains(frame.frameIndex), frame.strength.isFinite, (0...1).contains(frame.strength) else { throw H3Error.invalid("Keyframes must lie within the clip with strength between zero and one.") }
        }
        for path in keyframes.map(\.imagePath) + [endImage].compactMap({ $0 }) {
            guard path.hasPrefix("/"), (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { throw H3Error.invalid("A video input image is missing. Choose it again.") }
        }
    }
    public mutating func preserve(in folder: URL) throws {
        func copy(_ path: String, _ name: String) throws -> String {
            let source = URL(fileURLWithPath: path)
            let destination = folder.appendingPathComponent(name + "." + source.pathExtension)
            if source.standardizedFileURL != destination.standardizedFileURL { try FileManager.default.copyItem(at: source, to: destination) }
            return destination.path
        }
        if let path = endImage { endImage = try copy(path, "end-image") }
        for index in keyframes.indices { keyframes[index].imagePath = try copy(keyframes[index].imagePath, "keyframe-\(index)") }
    }
}
