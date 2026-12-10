import SwiftUI
import H3Core

struct HuggingFaceImportView: View {
    @EnvironmentObject var studio: Studio
    @State private var repository = ""
    @State private var resolvedRepository = ""
    @State private var info: HuggingFaceRepository?
    @State private var artifactID = ""
    @State private var lookingUp = false
    @State private var lookupError: String?
    private var unavailable: Bool { studio.busy || studio.downloading || studio.checking }
    private var selected: HuggingFaceRepository.Artifact? { info?.checkpoints.first { $0.id == artifactID } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Add from Hugging Face", systemImage: "plus.circle").font(Studi0Theme.font(size: 16, weight: .medium))
            Text("Download and convert public, single-file SDXL Base or SD 1.x safetensors checkpoints. The engine detects the architecture before conversion. Specialized Turbo, Lightning, LCM, inpainting, LoRA and other architectures are not supported by this import flow.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Studi0Field(placeholder: "owner/model or https://huggingface.co/owner/model", text: $repository)
                    .onChange(of: repository) { _, _ in info = nil; artifactID = ""; lookupError = nil }
                Button("Look up") { lookup() }.disabled(lookingUp || repository.isEmpty || unavailable)
            }
            if lookingUp { ProgressView("Reading repository files…").controlSize(.small) }
            if let lookupError { Text(lookupError).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            if let info {
                if info.checkpoints.isEmpty {
                    Text("No single-file safetensors checkpoints found. Choose a repository containing a full checkpoint at its top level; sharded Diffusers repositories and adapters are not supported.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Picker("Checkpoint", selection: $artifactID) {
                        ForEach(info.checkpoints) { artifact in
                            Text("\(artifact.rfilename) · \(ByteCountFormatter.string(fromByteCount: artifact.bytes, countStyle: .file))").tag(artifact.id)
                        }
                    }.disabled(unavailable)
                    Text("Revision \(info.sha.prefix(12)) · source SHA-256 will be checked. Conversion and companion weights require additional space; the original download is kept for resume and provenance.").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Link("Read model card & license ↗", destination: URL(string: "https://huggingface.co/\(resolvedRepository)/blob/\(info.sha)/README.md")!)
                        Spacer()
                        Button("Download & add model") {
                            if let selected { studio.importHuggingFace(repository: resolvedRepository, revision: info.sha, artifact: selected) }
                        }.buttonStyle(Studi0ButtonStyle(prominent: true)).disabled(unavailable || selected?.lfs == nil)
                    }
                }
            }
            if studio.downloading {
                ProgressView(value: studio.downloadFraction)
                HStack { Text(studio.downloadStatus).font(.caption); Spacer(); Button("Stop install") { studio.stopDownload() } }
            } else if !studio.downloadStatus.isEmpty { Text(studio.downloadStatus).font(.caption).foregroundStyle(.secondary) }
        }.disabled(lookingUp && unavailable)
    }
    private func lookup() {
        lookingUp = true; lookupError = nil; info = nil
        let entered = repository
        Task {
            defer { lookingUp = false }
            do {
                let id = try HuggingFaceRepository.repositoryID(entered)
                let url = URL(string: "https://huggingface.co/api/models/\(id)?blobs=true")!
                var request = URLRequest(url: url); request.timeoutInterval = 30
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let response = response as? HTTPURLResponse, response.statusCode == 200 else { throw H3Error.invalid("Repository unavailable. Enter a public, ungated model repository; private access tokens are not used.") }
                let result = try JSONDecoder().decode(HuggingFaceRepository.self, from: data)
                guard entered == repository else { return }
                resolvedRepository = id; info = result; artifactID = result.checkpoints.first?.id ?? ""
            } catch { if entered == repository { lookupError = error.localizedDescription } }
        }
    }
}

struct ImportedModelSettingsView: View {
    @EnvironmentObject var studio: Studio
    let model: GenerationModel
    @State private var steps = 25
    @State private var guidance = 7.0
    @State private var notes = ""
    var body: some View {
        DisclosureGroup("Checkpoint notes & recommended defaults") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Use the author's model card to choose this checkpoint's defaults and record its strengths, weaknesses or prompt tips. These notes also appear on hover.").font(.caption).foregroundStyle(.secondary)
                Picker("Default steps", selection: $steps) {
                    ForEach(model.stepPresets, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Default guidance", selection: $guidance) {
                    ForEach(model.guidancePresets, id: \.self) { Text($0.formatted()).tag($0) }
                }
                OverlayTextEditor(text: $notes).frame(height: 80).background(Studi0Theme.background).clipShape(RoundedRectangle(cornerRadius: 6))
                Button("Save model guidance & defaults") { studio.updateImportedModel(model, steps: steps, guidance: guidance, notes: notes) }
                    .disabled(studio.busy || studio.downloading || studio.checking)
                if let card = model.imported?.modelCard {
                    DisclosureGroup("Saved Hugging Face model card") {
                        ScrollView { Text(card).font(.system(size: 11)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).background(OverlayScrollTreatment()) }.frame(height: 220)
                    }
                }
            }.padding(.vertical, 8)
        }.onAppear { steps = model.defaultSteps; guidance = model.defaultGuidance; notes = model.imported?.notes ?? "" }
    }
}
