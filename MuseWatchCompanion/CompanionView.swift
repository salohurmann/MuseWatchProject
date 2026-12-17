import SwiftUI
import Combine
import WatchConnectivity

final class WatchBridge: NSObject, ObservableObject, WCSessionDelegate {
    @Published var isPaired = false
    @Published var isWatchAppInstalled = false
    @Published var isReachable = false
    @Published var feedbackMessage = ""

    override init() {
        super.init()
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }

    func syncServerURL(_ url: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard URL(string: trimmed) != nil else {
            feedbackMessage = "URL inválida. Use ws://IP:8080 ou wss://..."
            return
        }

        UserDefaults.standard.set(trimmed, forKey: "muse_server_url")

        guard WCSession.isSupported() else {
            feedbackMessage = "URL salva localmente."
            return
        }

        let session = WCSession.default
        do {
            try session.updateApplicationContext(["serverURL": trimmed])
            if session.isReachable {
                session.sendMessage(["serverURL": trimmed], replyHandler: nil, errorHandler: nil)
            }
            feedbackMessage = "Sincronizado com o Apple Watch!"
        } catch {
            feedbackMessage = "Salvo. Abra o MuseWatch no relógio para sincronizar."
        }
    }

    private func refreshState(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isPaired = session.isPaired
            self.isWatchAppInstalled = session.isWatchAppInstalled
            self.isReachable = session.isReachable
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        refreshState(session)
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        refreshState(session)
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        refreshState(session)
    }
}

struct CompanionView: View {
    @StateObject private var bridge = WatchBridge()
    @State private var serverURL: String = UserDefaults.standard.string(forKey: "muse_server_url") ?? "ws://192.168.15.3:8080"

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                // Mini preview estático clean do Muse
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(red: 0.34, green: 0.64, blue: 1.0).opacity(0.35), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 90
                            )
                        )
                        .frame(width: 170, height: 170)

                    RoundedRectangle(cornerRadius: 42, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.34, green: 0.64, blue: 1.0), Color(red: 0.46, green: 0.34, blue: 0.98)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 112, height: 102)
                        .overlay {
                            HStack(spacing: 22) {
                                Capsule().fill(.white).frame(width: 11, height: 16)
                                Capsule().fill(.white).frame(width: 11, height: 16)
                            }
                            .offset(y: -4)
                        }
                }

                VStack(spacing: 6) {
                    Text("MuseWatch")
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(bridge.isWatchAppInstalled ? .green : .orange)
                            .frame(width: 7, height: 7)
                        Text(bridge.isWatchAppInstalled ? "Apple Watch conectado" : "Aguardando instalação no Watch")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("ENDEREÇO DO MUSE-PROXY")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.45))

                    TextField("ws://192.168.15.3:8080", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)

                    Button {
                        bridge.syncServerURL(serverURL)
                    } label: {
                        Text("Sincronizar com o Apple Watch")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 0.34, green: 0.64, blue: 1.0), Color(red: 0.46, green: 0.34, blue: 0.98)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                            .foregroundStyle(.white)
                    }

                    if !bridge.feedbackMessage.isEmpty {
                        Text(bridge.feedbackMessage)
                            .font(.caption)
                            .foregroundStyle(.mint)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 24)

                Spacer()
            }
        }
    }
}
