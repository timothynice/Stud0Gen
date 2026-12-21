import XCTest
@testable import H3Core

final class VideoInputsTests: XCTestCase {
    func testFrameValidationAndPreservation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let image = root.appendingPathComponent("source.png")
        try Data([1, 2, 3]).write(to: image)
        let ends = VideoInputs(endImage: image.path)
        XCTAssertThrowsError(try ends.validate(startImage: "", frames: 49, extending: false))
        XCTAssertNoThrow(try ends.validate(startImage: image.path, frames: 49, extending: false))
        var inputs = VideoInputs(keyframes: [.init(imagePath: image.path, frameIndex: 0), .init(imagePath: image.path, frameIndex: 48, strength: 0.5)])
        XCTAssertNoThrow(try inputs.validate(startImage: "", frames: 49, extending: false))
        XCTAssertThrowsError(try inputs.validate(startImage: image.path, frames: 49, extending: false))
        XCTAssertThrowsError(try inputs.validate(startImage: "", frames: 48, extending: false))
        XCTAssertThrowsError(try inputs.validate(startImage: "", frames: 49, extending: true))
        try inputs.preserve(in: root)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: inputs.keyframes[1].imagePath)), Data([1, 2, 3]))
        inputs.keyframes[1].frameIndex = 0
        XCTAssertThrowsError(try inputs.validate(startImage: "", frames: 49, extending: false))
    }
    func testControlRoundTripAndModelGate() throws {
        var request = ControlRequest(modelID: "ltx25-fast", prompt: "A quiet coast", videoInputs: VideoInputs(audio: false))
        let decoded = try ControlStore.decoder.decode(ControlRequest.self, from: ControlStore.encoder.encode(request))
        XCTAssertEqual(decoded, request)
        XCTAssertEqual(try decoded.generation().videoInputs?.audio, false)
        request.modelID = "sdxl"
        XCTAssertThrowsError(try request.generation())
    }
    func testAdvertisedKeyframeLimitsAndInvalidInputs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let image = root.appendingPathComponent("anchor.png")
        try Data([1]).write(to: image)
        let ten = VideoInputs(keyframes: (0..<10).map {
            VideoKeyframe(imagePath: image.path, frameIndex: $0 * 4, strength: Double($0) / 9)
        })
        XCTAssertNoThrow(try ten.validate(startImage: "", frames: 49, extending: false))
        var invalid = ten
        invalid.keyframes.append(.init(imagePath: image.path, frameIndex: 48))
        XCTAssertThrowsError(try invalid.validate(startImage: "", frames: 49, extending: false))
        for strength in [-0.1, 1.1, Double.nan, Double.infinity] {
            invalid = ten
            invalid.keyframes[0].strength = strength
            XCTAssertThrowsError(try invalid.validate(startImage: "", frames: 49, extending: false))
        }
        invalid = ten
        invalid.endImage = image.path
        XCTAssertThrowsError(try invalid.validate(startImage: image.path, frames: 49, extending: false))
        invalid = ten
        invalid.cameraMotion = "unsupported"
        XCTAssertThrowsError(try invalid.validate(startImage: "", frames: 49, extending: false))
        invalid = ten
        invalid.keyframes[0].imagePath = root.path
        XCTAssertThrowsError(try invalid.validate(startImage: "", frames: 49, extending: false))
    }
}
