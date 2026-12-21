import Foundation

public enum GenerationBackend: String, Codable { case h3, drawThings, ltxDesktop }
public enum MediaKind: String, Codable { case image, video }

/// A model is a complete recipe, including the companion weights required by its engine.
public struct GenerationModel: Identifiable, Codable, Equatable {
    public let id: String
    public let name: String
    public let backend: GenerationBackend
    public let mediaKind: MediaKind
    public let filename: String
    public let requiredFiles: [String]
    public let defaultWidth: Int
    public let defaultHeight: Int
    public let defaultFrames: Int
    public let defaultSteps: Int
    public let defaultGuidance: Double
    public let fps: Int
    public var supportsVideoInputs: Bool { backend == .ltxDesktop }
    public let supportsInputImage: Bool
    public var imported: ImportedModelInfo? = nil
    public var recipeID: String { imported?.profileID ?? id }
    public var isVideo: Bool { mediaKind == .video }
    public func missingFiles(in root: URL) -> [String] {
        requiredFiles.filter { file in
            let url = root.appendingPathComponent(file)
            return ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) == 0
        }
    }
}

public enum ModelCatalog {
    public static let h3 = GenerationModel(id: "h3", name: "MiniMax H3", backend: .h3, mediaKind: .video, filename: "h3", requiredFiles: ["h3/NOTICE"], defaultWidth: 384, defaultHeight: 256, defaultFrames: 56, defaultSteps: 4, defaultGuidance: 1, fps: 24, supportsInputImage: false)
    public static var customModels: [GenerationModel] = []
    public static var all: [GenerationModel] { builtIn + customModels }
    private static let ltxDistilledCompanions = [
        "ltx_2.3_audio_video_vae_f16.ckpt",
        "gemma_3_12b_it_qat_q8p.ckpt",
        "gemma_3_12b_it_qat_q8p.ckpt-tensordata",
        "ltx_2.3_spatial_upscaler_x2_1.1_f16.ckpt",
        "ltx_2.3_spatial_upscaler_x1.5_f16.ckpt"
    ]
    private static let ltx25Files = [
        "ltx-2.5-22b-distilled-transformer-bf16.safetensors",
        "ltx-2.5-latent-spatial-upscaler-x2-bf16-1.0.safetensors",
        "ltx-2.5-video-vae-bf16.safetensors",
        "ltx-2.5-video-vae-conv-bf16.safetensors",
        "ltx-2.5-audio-vae-bf16.safetensors",
        "gemma4-12b-with-proj-ltx-2.5-bf16.safetensors"
    ].map { "ltx-2.5/" + $0 }
    public static let ltx25 = GenerationModel(id: GenerationPresets.ltx25, name: "LTX 2.5 Fast", backend: .ltxDesktop,
        mediaKind: .video, filename: ltx25Files[0], requiredFiles: ltx25Files, defaultWidth: 1024,
        defaultHeight: 576, defaultFrames: 121, defaultSteps: 8, defaultGuidance: 1, fps: 24, supportsInputImage: true)
    public static let builtIn: [GenerationModel] = [
        GenerationModel(id: "ltx23-distilled", name: "LTX-2.3 22B [distilled] 1.1", backend: .drawThings, mediaKind: .video, filename: "ltx_2.3_22b_distilled_1.1_q8p.ckpt", requiredFiles: ["ltx_2.3_22b_distilled_1.1_q8p.ckpt"] + ltxDistilledCompanions, defaultWidth: 512, defaultHeight: 320, defaultFrames: 49, defaultSteps: 8, defaultGuidance: 1, fps: 25, supportsInputImage: true),
        GenerationModel(id: "ltx23-distilled-i8", name: "LTX-2.3 22B [distilled] 1.1 (8-bit S)", backend: .drawThings, mediaKind: .video, filename: "ltx_2.3_22b_distilled_1.1_i8x.ckpt", requiredFiles: ["ltx_2.3_22b_distilled_1.1_i8x.ckpt"] + ltxDistilledCompanions, defaultWidth: 512, defaultHeight: 320, defaultFrames: 49, defaultSteps: 8, defaultGuidance: 1, fps: 25, supportsInputImage: true),
        GenerationModel(id: "ernie-turbo", name: "ERNIE Image Turbo 1.0 (8-bit S)", backend: .drawThings, mediaKind: .image, filename: "ernie_image_turbo_i8x.ckpt", requiredFiles: ["ernie_image_turbo_i8x.ckpt", "flux_2_vae_f16.ckpt", "ministral_3_3b_q8p.ckpt", "ministral_3_3b_q8p.ckpt-tensordata"], defaultWidth: 1024, defaultHeight: 1024, defaultFrames: 1, defaultSteps: 8, defaultGuidance: 1, fps: 24, supportsInputImage: false),
        GenerationModel(id: "wan22-ti2v", name: "Wan 2.2 TI2V 5B (8-bit)", backend: .drawThings, mediaKind: .video, filename: "wan_v2.2_5b_ti2v_q8p.ckpt", requiredFiles: ["wan_v2.2_5b_ti2v_q8p.ckpt", "wan_v2.2_video_vae_f16.ckpt", "umt5_xxl_encoder_q8p.ckpt", "umt5_xxl_encoder_q8p.ckpt-tensordata"], defaultWidth: 640, defaultHeight: 384, defaultFrames: 49, defaultSteps: 20, defaultGuidance: 5, fps: 24, supportsInputImage: true),
        GenerationModel(id: "sdxl", name: "SDXL Base v1.0 (8-bit)", backend: .drawThings, mediaKind: .image, filename: "sd_xl_base_1.0_q6p_q8p.ckpt", requiredFiles: ["sd_xl_base_1.0_q6p_q8p.ckpt", "sdxl_vae_v1.0_f16.ckpt", "clip_vit_l14_f16.ckpt", "open_clip_vit_bigg14_f16.ckpt"], defaultWidth: 1024, defaultHeight: 1024, defaultFrames: 1, defaultSteps: 25, defaultGuidance: 7, fps: 24, supportsInputImage: true),
        GenerationModel(id: "flux2-klein", name: "FLUX.2 [klein] 9B KV (8-bit S)", backend: .drawThings, mediaKind: .image, filename: "flux_2_klein_9b_kv_i8x.ckpt", requiredFiles: ["flux_2_klein_9b_kv_i8x.ckpt", "flux_2_vae_f16.ckpt", "qwen_3_8b_q8p.ckpt", "qwen_3_8b_q8p.ckpt-tensordata"], defaultWidth: 1024, defaultHeight: 1024, defaultFrames: 1, defaultSteps: 4, defaultGuidance: 1, fps: 24, supportsInputImage: true),
        GenerationModel(id: "flux3-klein", name: "FLUX.3 [klein] 5.6B (8-bit S)", backend: .drawThings, mediaKind: .image, filename: "flux_3_klein_i8x.ckpt", requiredFiles: ["flux_3_klein_i8x.ckpt", "qwen_3_vl_4b_instruct_i8x.ckpt", "flux_2_vae_f16.ckpt"], defaultWidth: 1024, defaultHeight: 1024, defaultFrames: 1, defaultSteps: 16, defaultGuidance: 1, fps: 24, supportsInputImage: true),
        GenerationModel(id: "moss-image", name: "MOSS Image SFT (8-bit S)", backend: .drawThings, mediaKind: .image, filename: "moss_image_sft_i8x.ckpt", requiredFiles: ["moss_image_sft_i8x.ckpt", "qwen_3.5_9b_i5x.ckpt", "flux_2_vae_f16.ckpt"], defaultWidth: 1024, defaultHeight: 1024, defaultFrames: 1, defaultSteps: 30, defaultGuidance: 3, fps: 24, supportsInputImage: false),
        ltx25, h3
    ]
    public static func model(id: String) -> GenerationModel? { all.first { $0.id == id } }
}
