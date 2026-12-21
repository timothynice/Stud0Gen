import Foundation

/// Curated recipes for the engines supported by this release, not hardware guarantees.
public extension GenerationModel {
    /// Describes the input exposed by our current bridge, not every upstream workflow.
    var inputImageLabel: String { isVideo ? "Start image" : "Reference image" }
    /// FLUX.3 conditions on the reference while sampling from noise. A partial
    /// img2img schedule can simply reconstruct the input instead of applying edits.
    var inputImageStrength: Double { recipeID == "flux3-klein" ? 1 : 0.75 }
    var imageInputGuidance: String {
        guard supportsInputImage else { return "Text input only in Stud0Gen; no image inputs." }
        if backend == .ltxDesktop { return "One start image with an optional end image, or up to ten timed keyframes. Separate subject/style references are not supported by this Fast workflow." }
        if isVideo { return "One start image to guide the opening of the video. End frames, timed keyframes and separate subject/style references are not supported in Stud0Gen." }
        return "One reference image per generation. Multiple image references are not supported in Stud0Gen."
    }
    var canvasPresets: [String] { GenerationPresets.canvases(recipeID, video: isVideo, width: defaultWidth, height: defaultHeight) }
    var framePresets: [Int] { isVideo ? GenerationPresets.durationPresets(id, defaultFrames: defaultFrames, fps: fps) : [1] }
    var stepPresets: [Int] { GenerationPresets.steps(recipeID, default: defaultSteps) }
    var guidancePresets: [Double] { GenerationPresets.guidance(recipeID, default: defaultGuidance) }
    var supportsNegativePrompt: Bool { GenerationPresets.supportsNegativePrompt(recipeID) }
    var strengths: String {
        switch recipeID {
        case "sd1": return "Compact still-image workflows at 512 pixels, with reference images and negative prompts. Family guidance; checkpoint style depends on its training."
        case "sdxl": return "General-purpose still images, illustration, and flexible guidance with negative prompts."
        case "flux3-klein": return "Compact image generation and editing with FLUX.3 klein."
        case "moss-image": return "Still images, text rendering and layout-oriented generation."
        case "flux2-klein": return "Quick four-step still-image drafts and reference-image workflows."
        case "ernie-turbo": return "Quick eight-step text-to-image exploration."
        case "wan22-ti2v": return "Silent text-to-video and image-to-video with adjustable guidance."
        case GenerationPresets.ltx25: return "Generate up to 20 seconds at 24 fps with audio, or extend a finished clip."
        case "h3": return "Text-to-video with synchronized audio; fast adapter or base quality."
        default: return "Text-to-video and image-to-video with generated audio at 25 fps."
        }
    }
    var weaknesses: String {
        switch recipeID {
        case "sd1": return "Older 512-pixel model family; large canvases, fine text and anatomy can need retries. Consult the checkpoint model card for training-specific tradeoffs."
        case "sdxl": return "More sampling steps than distilled image models; fine text and anatomy can need retries."
        case "flux2-klein", "flux3-klein", "ernie-turbo": return "Distilled settings favor speed; more steps or guidance do not necessarily improve results."
        case "moss-image": return "Larger text encoder and more sampling steps than distilled image models."
        case "wan22-ti2v": return "No audio output; longer clips and larger canvases increase memory use and render time."
        case GenerationPresets.ltx25: return "Longer or larger clips use more unified memory. Try 540p first."
        case "h3": return "Very large weights (~128 GB), 48 GB+ memory and 45 GiB free scratch space."
        default: return "Large model and text encoder; loading can take minutes. Audio and motion may need retries."
        }
    }
    var limitations: String {
        if backend == .ltxDesktop { return "540p and 720p portrait or landscape presets at 24 fps. Fixed Fast sampling. \(imageInputGuidance) Extend keeps the source video settings." }
        let input = imageInputGuidance + (supportsInputImage ? " The image uses fixed \(inputImageStrength) strength and center crop." : "")
        if backend == .h3 { return "\(input) 24 fps; 22, 56 or 124 frames; dimensions in multiples of 32. Negative prompts unavailable."
        }
        let temporal = isVideo ? " \(fps) fps; \(id.hasPrefix("ltx") ? "8n+1" : "4n+1") frames, 9–257." : " PNG images; no duration or audio controls."
        return "\(input) Dimensions in multiples of 64, 128–2048 per side.\(temporal) Presets are starting points, not memory guarantees."
    }
    var guide: String {
        let body = "Strengths: \(strengths)\n\nTradeoffs: \(weaknesses)\n\nLimits: \(limitations)"
        guard let source = imported else { return body }
        return "\(name)\nImported \(source.profileID == "sd1" ? "SD 1.x" : "SDXL") recipe · \(defaultSteps) steps · guidance \(defaultGuidance)\n\n\(source.notes ?? "Family guidance below; consult the pinned model card for checkpoint-specific details.")\n\n\(body)"
    }
    var huggingFaceURL: URL {
        if backend == .ltxDesktop { return URL(string: "https://huggingface.co/Lightricks/LTX-2.5")! }
        if let source = imported { return URL(string: "https://huggingface.co/\(source.repository)/blob/\(source.revision)/README.md")! }
        var components = URLComponents(string: "https://huggingface.co/models")!
        let query: String
        switch recipeID {
        case "h3": query = "MiniMax-H3"
        case "sdxl": query = "stable-diffusion-xl-base-1.0"
        case "flux3-klein": query = "flux-3-image-klein"
        case "moss-image": query = "MOSS-Image-SFT"
        case "flux2-klein": query = "FLUX.2-klein"
        case "ernie-turbo": query = "ERNIE-Image-Turbo"
        case "wan22-ti2v": query = "Wan2.2-TI2V-5B"
        default: query = "LTX-2.3"
        }
        components.queryItems = [URLQueryItem(name: "search", value: query)]
        return components.url!
    }
}
