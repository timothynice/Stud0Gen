import Foundation

/// Shared by the Mac and phone so a duration always resolves to the same valid request.
public enum GenerationPresets {
    public static let ltx25 = "ltx25-fast"
    public static let extensionSeconds = [4, 6, 8, 10, 12]
    public static let ltx25Seconds = [2, 3, 4, 5, 6, 8, 10, 20]
    public static let ltx25Canvases = ["1024 × 576", "1280 × 704", "576 × 1024", "704 × 1280"]
    public static func frameRate(_ modelID: String) -> Int {
        modelID.hasPrefix("ltx") && modelID != ltx25 ? 25 : 24
    }
    public static func durationLabel(_ frames: Int, modelID: String, fps: Int) -> String {
        durationLabel(modelID == ltx25 ? frames - 1 : frames, fps: fps)
    }
    public static func extensionFrames(seconds: Int, fps: Int) -> Int {
        ((seconds * fps + 7) / 8) * 8
    }


    public static func validFrames(_ modelID: String) -> [Int] {
        if modelID == ltx25 { return ltx25Seconds.map { $0 * 24 + 1 } }
        if modelID == "h3" { return [22, 56, 124] }
        let strideSize = modelID.hasPrefix("ltx") ? 8 : 4
        return Array(stride(from: 9, through: 257, by: strideSize))
    }

    public static func frames(seconds: Double, modelID: String, fps: Int) -> Int? {
        guard seconds.isFinite, seconds > 0, fps > 0 else { return nil }
        let choices = validFrames(modelID)
        let desired = min(seconds, Double(choices.last!) / Double(fps)) * Double(fps)
        return choices.min { abs(Double($0) - desired) < abs(Double($1) - desired) }
    }

    public static func durationLabel(_ frames: Int, fps: Int) -> String {
        (Double(frames) / Double(fps)).formatted(.number.precision(.fractionLength(0...2))) + " s"
    }

    public static func durationPresets(_ modelID: String, defaultFrames: Int, fps: Int) -> [Int] {
        let valid = validFrames(modelID)
        if modelID == "h3" || modelID == ltx25 { return valid }
        let seconds: [Double] = [0.5, 1, 2, 3, 4, 5, 6, 8, 10]
        return Array(Set(seconds.compactMap { frames(seconds: $0, modelID: modelID, fps: fps) }
                         + [valid[0], valid[valid.count - 1]] + (valid.contains(defaultFrames) ? [defaultFrames] : []))).sorted()
    }

    public static func supportsNegativePrompt(_ recipe: String) -> Bool {
        ["sdxl", "sd1", "wan22-ti2v", "moss-image", ltx25].contains(recipe)
    }

    public static func canvases(_ recipe: String, video: Bool, width: Int, height: Int) -> [String] {
        if recipe == ltx25 { return ltx25Canvases }
        let sizes: [String]
        if recipe == "h3" {
            sizes = ["384 × 256", "640 × 352", "352 × 640", "512 × 512", "832 × 480", "480 × 832"]
        } else if video {
            sizes = ["384 × 256", "512 × 320", "640 × 384", "512 × 512", "768 × 448", "448 × 768", "1280 × 704", "704 × 1280"]
        } else if recipe == "sd1" {
            sizes = ["512 × 512", "768 × 512", "512 × 768", "768 × 768"]
        } else {
            sizes = ["768 × 768", "1024 × 1024", "1152 × 768", "768 × 1152", "1344 × 768", "768 × 1344"]
        }
        var seen = Set<String>()
        return (["\(width) × \(height)"] + sizes).filter { seen.insert($0).inserted }
    }

    public static func steps(_ recipe: String, default value: Int) -> [Int] {
        let presets: [Int]
        switch recipe {
        case ltx25: return [8]
        case "h3": return [4, 49]
        case "sd1", "sdxl", "moss-image": presets = [15, 20, 25, 30, 40, 50, 60]
        case "wan22-ti2v": presets = [10, 15, 20, 25, 30, 40, 50]
        case "flux2-klein": presets = [4, 6, 8]
        case "flux3-klein": presets = [12, 16, 20]
        case "ernie-turbo": presets = [4, 6, 8, 10, 12]
        default: presets = [4, 8, 12, 16]
        }
        return Array(Set(presets + [value])).sorted()
    }

    public static func guidance(_ recipe: String, default value: Double) -> [Double] {
        let presets: [Double]
        switch recipe {
        case "sd1", "sdxl", "moss-image": presets = [3, 4, 5, 6, 7, 7.5, 8, 9, 10, 12]
        case "wan22-ti2v": presets = [2, 3, 4, 5, 6, 7, 8]
        default: presets = [1]
        }
        return Array(Set(presets + [value])).sorted()
    }
}
