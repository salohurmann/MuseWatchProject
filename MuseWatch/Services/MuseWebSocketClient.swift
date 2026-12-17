import Foundation
import Combine
import WatchKit
import WatchConnectivity

final class MuseWebSocketClient: NSObject, ObservableObject, WCSessionDelegate {
    @Published var state: MuseState = .idle
    @Published var isConnected = false
    @Published var transcripts: [TranscriptItem] = []

    private static let serverURLKey = "muse_server_url"
    private static let defaultServerURL = "ws://192.168.15.3:8080"

    private var serverURL: URL {
        let saved = UserDefaults.standard.string(forKey: Self.serverURLKey) ?? Self.defaultServerURL
        return URL(string: saved) ?? URL(string: Self.defaultServerURL)!
    }

    private let session = URLSession(configuration: .default)
    private var task: URLSessionWebSocketTask?
    private let audioManager: RealtimeAudioManager
    private var shouldReconnect = false
    private var reconnectWorkItem: DispatchWorkItem?

    init(audioManager: RealtimeAudioManager) {
        self.audioManager = audioManager
        super.init()

        self.audioManager.onAudioChunk = { [weak self] data in
            self?.sendAudio(data)
        }

        if WCSession.isSupported() {
            let wc = WCSession.default
            wc.delegate = self
            wc.activate()
        }
    }

    func updateServerURL(_ urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard URL(string: trimmed) != nil else { return }
        UserDefaults.standard.set(trimmed, forKey: Self.serverURLKey)
        DispatchQueue.main.async {
            self.connect()
        }
    }

    func connect() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil

        shouldReconnect = true
        let wsTask = session.webSocketTask(with: serverURL)
        task = wsTask
        wsTask.resume()
        isConnected = true
        listen()
    }

    func disconnect() {
        shouldReconnect = false
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        isConnected = false
    }

    func startListening() {
        if !isConnected { connect() }
        audioManager.stopPlayback()
        sendCommand("start_listening")
        audioManager.startCapturing()
        state = .listening
        WKInterfaceDevice.current().play(.start)
    }

    func stopListening() {
        audioManager.stopCapturing()
        sendCommand("stop_listening")
        state = .thinking
        WKInterfaceDevice.current().play(.click)
    }

    func interrupt() {
        audioManager.stopPlayback()
        audioManager.stopCapturing()
        sendCommand("interrupt")
        state = .idle
        WKInterfaceDevice.current().play(.directionDown)
    }

    private func sendCommand(_ type: String) {
        let command = ClientCommand(type: type)
        guard let data = try? JSONEncoder().encode(command),
              let json = String(data: data, encoding: .utf8) else {
            return
        }

        task?.send(.string(json)) { error in
            if let error {
                print("[WebSocket] Erro ao enviar comando '\(type)': \(error.localizedDescription)")
            }
        }
    }

    private func sendAudio(_ data: Data) {
        guard isConnected, state == .listening else { return }
        task?.send(.data(data)) { error in
            if let error {
                print("[WebSocket] Erro ao enviar áudio: \(error.localizedDescription)")
            }
        }
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }

            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    self.handleTextMessage(text)
                case .data(let data):
                    self.audioManager.playAudioChunk(data)
                @unknown default:
                    break
                }
                self.listen()

            case .failure(let error):
                print("[WebSocket] Conexão interrompida: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.isConnected = false
                    if self.shouldReconnect {
                        self.state = .error
                        self.scheduleReconnect()
                    }
                }
            }
        }
    }

    private func handleTextMessage(_ text: String) {
        guard let data = text.data(using: .utf8),
              let event = try? JSONDecoder().decode(ServerEvent.self, from: data) else {
            return
        }

        DispatchQueue.main.async {
            switch event.type {
            case "state":
                if let value = event.value, let newState = MuseState(rawValue: value) {
                    self.state = newState
                    if newState == .error {
                        WKInterfaceDevice.current().play(.failure)
                    } else if newState == .speaking {
                        WKInterfaceDevice.current().play(.notification)
                    }
                }

            case "transcript":
                if let content = event.text, !content.isEmpty {
                    let item = TranscriptItem(role: event.role ?? "assistant", text: content)
                    self.transcripts.append(item)
                    if self.transcripts.count > 50 {
                        self.transcripts.removeFirst(self.transcripts.count - 50)
                    }
                }

            default:
                break
            }
        }
    }

    private func scheduleReconnect() {
        reconnectWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.shouldReconnect, !self.isConnected else { return }
            self.connect()
        }
        reconnectWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: workItem)
    }

    // MARK: - WCSessionDelegate (sincroniza URL do servidor enviada pelo iPhone)

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let saved = session.receivedApplicationContext["serverURL"] as? String {
            updateServerURL(saved)
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if let url = applicationContext["serverURL"] as? String {
            updateServerURL(url)
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        if let url = message["serverURL"] as? String {
            updateServerURL(url)
        }
    }
}
