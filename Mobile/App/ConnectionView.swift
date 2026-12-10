import SwiftUI
import ReachKit

struct ConnectionView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @State private var invitation = ""
    @State private var showInvitation = false
    @State private var confirmForget = false
    @State private var importError: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if store.peer.requiresApproval { PairingView() }
                    else {
                        VStack(alignment: .leading, spacing: 12) {
                            Image(systemName: "desktopcomputer.and.iphone").font(.system(size: 38, weight: .light)).foregroundStyle(StudioTheme.yellow)
                            Text("Your Mac.\nWithin reach.").font(StudioTheme.font(30, weight: .semibold))
                            Text("Use the models you already have, through a private connection to Reach on your Mac.").font(StudioTheme.font(13)).foregroundStyle(StudioTheme.muted)
                        }
                        if store.connected {
                            StudioCard {
                                VStack(alignment: .leading, spacing: 12) {
                                    Label(store.hostName, systemImage: "checkmark.shield").font(StudioTheme.font(17, weight: .semibold)).foregroundStyle(StudioTheme.yellow)
                                    Text(store.authorized ? "Connected for generation and file transfer. Desktop control stays in Reach." : "Open Reach’s panel on your Mac and approve Studi0Gen access. Then check access here.")
                                        .font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                                    if !store.authorized { Button("Check access") { Task { await store.refresh() } }.buttonStyle(StudioAction(primary: true)).disabled(store.busy) }
                                    Button("Disconnect") { store.disconnect() }.font(StudioTheme.font(12))
                                }
                            }
                        } else {
                            Text(store.peer.state).font(StudioTheme.font(12)).foregroundStyle(StudioTheme.yellow).accessibilityIdentifier("connection-status")
                        }
                        if !store.savedMacs.isEmpty {
                            SectionCaption(title: "Your Macs")
                            ForEach(store.savedMacs) { mac in
                                deviceButton(mac.name, detail: mac.relay == nil ? "Nearby access" : "Nearby & remote access") { store.connect(mac) }
                            }
                        }
                        SectionCaption(title: "Nearby")
                        if store.nearby.isEmpty {
                            Text("Looking for Macs running Reach…").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                        }
                        ForEach(store.nearby) { host in deviceButton(host.name, detail: "Tap to pair securely") { store.connect(host) } }
                        Button { showInvitation.toggle() } label: { Label("Add a Mac by invitation", systemImage: "link") }.font(StudioTheme.font(13)).frame(minHeight: 44)
                        if showInvitation {
                            StudioCard {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Copy a private Remote Access invitation from Reach on your Mac. Keep it private.").font(StudioTheme.font(12)).foregroundStyle(StudioTheme.muted)
                                    SecureField("Private Reach invitation", text: $invitation).textInputAutocapitalization(.never).autocorrectionDisabled().font(StudioTheme.font(12))
                                    PasteButton(payloadType: String.self) { values in invitation = values.first ?? "" }.labelStyle(.titleOnly)
                                    if let importError { Text(importError).font(StudioTheme.font(11)).foregroundStyle(.red) }
                                    Button("Connect securely") {
                                        do { try store.connectInvitation(invitation); invitation = ""; importError = nil }
                                        catch { importError = error.localizedDescription }
                                    }.buttonStyle(StudioAction(primary: true)).disabled(invitation.isEmpty)
                                }
                            }
                        }
                        StudioCard {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionCaption(title: "Before you connect")
                                setupStep("1", "Open Reach and Studi0Gen on your Mac.")
                                setupStep("2", "For first nearby pairing, use the same Wi-Fi and compare the codes on both devices.")
                                setupStep("3", "Approve generation access in Reach. Keep your Mac awake while you create.")
                                Text("Reach currently accepts one client at a time. Disconnect Reach on your phone before connecting this app.").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                            }
                        }
                        Label("End-to-end encrypted · Inference stays on your Mac", systemImage: "lock.shield").font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted)
                        if let notice = store.notice { Text(notice).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted) }
                        if !store.savedMacs.isEmpty {
                            Button("Forget paired Macs", role: .destructive) { confirmForget = true }.font(StudioTheme.font(12)).frame(minHeight: 44)
                        }
                        DisclosureGroup("Acknowledgments") {
                            Text((try? String(contentsOf: Bundle.main.url(forResource: "ReachKit-LICENSE", withExtension: "txt") ?? URL(fileURLWithPath: "/missing"))) ?? "ReachKit is MIT licensed. Poppins is licensed under the SIL Open Font License.")
                                .font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted)
                            Text((try? String(contentsOf: Bundle.main.url(forResource: "OFL", withExtension: "txt") ?? URL(fileURLWithPath: "/missing"))) ?? "")
                                .font(StudioTheme.font(10)).foregroundStyle(StudioTheme.muted)
                        }.font(StudioTheme.font(12))
                        Text("Studi0Gen \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") · \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")\nBy Timothy Nice").font(StudioTheme.font(9)).foregroundStyle(StudioTheme.muted)
                    }
                }.padding(24).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.background(StudioTheme.background).navigationTitle("Mac connection").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(store.peer.requiresApproval) } }
                .confirmationDialog("Forget all paired Macs?", isPresented: $confirmForget, titleVisibility: .visible) {
                    Button("Forget paired Macs", role: .destructive) { store.forgetDevices() }
                } message: { Text("Disconnects this app and removes its saved trust and invitations. Downloaded files stay on this device. Revoke this phone’s access in Reach on your Mac too.") }
        }.preferredColorScheme(.dark).interactiveDismissDisabled(store.peer.requiresApproval)
    }
    private func deviceButton(_ name: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            StudioCard {
                HStack(spacing: 14) {
                    Image(systemName: "desktopcomputer").font(.system(size: 24, weight: .light)).foregroundStyle(StudioTheme.yellow)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(name).font(StudioTheme.font(15, weight: .medium))
                        Text(detail).font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted)
                    }
                    Spacer(); Image(systemName: "arrow.up.right").foregroundStyle(StudioTheme.muted)
                }
            }
        }.buttonStyle(.plain).disabled(store.connected)
    }
    private func setupStep(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(StudioTheme.font(12, weight: .semibold)).foregroundStyle(StudioTheme.yellow)
            Text(text).font(StudioTheme.font(12)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PairingView: View {
    @EnvironmentObject private var store: WorkspaceStore
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "lock.shield").font(.system(size: 48, weight: .ultraLight)).foregroundStyle(StudioTheme.yellow)
            Text("Make sure it’s your Mac").font(StudioTheme.font(23, weight: .semibold)).multilineTextAlignment(.center)
            Text("Compare this code with Reach on your Mac. Approve only if both codes match.").font(StudioTheme.font(14)).foregroundStyle(StudioTheme.muted).multilineTextAlignment(.center)
            Text(store.peer.pairingCode ?? "••••••").font(.system(size: 40, weight: .medium, design: .monospaced)).tracking(7).foregroundStyle(StudioTheme.yellow)
                .minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("pairing-code")
            Button("The codes match") { store.peer.approvePairing() }.buttonStyle(StudioAction(primary: true)).accessibilityIdentifier("approve-pairing")
            Button("Cancel pairing", role: .cancel) { store.peer.rejectPairing(); store.disconnect() }.frame(minHeight: 44)
            Text("This grants a connection, not desktop control. Generation access is approved separately on your Mac.").font(StudioTheme.font(11)).foregroundStyle(StudioTheme.muted).multilineTextAlignment(.center)
        }.padding(.vertical, 32)
    }
}
