// Test-only host. Not part of any app target or distribution artifact.
import Foundation
import Combine

@main struct MobileIntegrationHost {
    @MainActor static func main() async throws {
        guard CommandLine.arguments.count == 4 else { fatalError("Expected test root, isolated library and simulator documents") }
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let library = URL(fileURLWithPath: CommandLine.arguments[2])
        let applications = URL(fileURLWithPath: CommandLine.arguments[3])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let namespace = "design.timothynice.studi0gen.review.\(UUID().uuidString)"
        try namespace.write(to: root.appendingPathComponent("namespace.txt"), atomically: true, encoding: .utf8)
        let grants = ReachServiceGrants(namespace: namespace + ".grants")
        let peer = ReachPeer(role: .host, name: "Studi0Gen Review Mac", storageNamespace: namespace)
        let service = Stud0GenService(root: root.appendingPathComponent("service"), library: library, grants: grants)
        defer { peer.stopHosting(); try? peer.forgetTrustedDevices(); try? grants.revokeAll(); try? ReachIdentityStore(namespace: namespace).deleteAll() }
        peer.onMessage = { message in
            guard case .serviceRequest(let request) = message, let identity = peer.remoteIdentity else { return }
            Task {
                let response = await service.handle(request, identity: identity, name: peer.remoteName)
                peer.send(.serviceResponse(response))
            }
        }
        peer.onAuthenticated = {
            guard let identity = peer.remoteIdentity else { return }
            // Synthetic fixture access only, scoped to this disposable library.
            try? grants.set(Set(ReachServiceScope.allCases), for: identity)
        }
        peer.startHosting()
        let deadline = Date().addingTimeInterval(900)
        while Date() < deadline && !FileManager.default.fileExists(atPath: root.appendingPathComponent("stop").path) {
            if let port = peer.listeningPort { try String(port).write(to: root.appendingPathComponent("port.txt"), atomically: true, encoding: .utf8) }
            let candidates = (try? FileManager.default.contentsOfDirectory(at: applications, includingPropertiesForKeys: nil)) ?? []
            if peer.requiresApproval, let code = peer.pairingCode,
               let codeFile = candidates.map({ $0.appendingPathComponent("Documents/review-pairing.txt") }).first(where: { (try? String(contentsOf: $0)) == code }) {
                // Both codes are compared before either fixture is trusted.
                peer.approvePairing()
                try "Matched both ephemeral codes".write(to: root.appendingPathComponent("pairing-verified.txt"), atomically: true, encoding: .utf8)
                try? FileManager.default.removeItem(at: codeFile)
            }
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
