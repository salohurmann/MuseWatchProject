import SwiftUI
import WatchKit

struct ContentView: View {
    @StateObject private var audioManager = RealtimeAudioManager()
    @StateObject private var client: MuseWebSocketClient
    @StateObject private var motionManager = WristMotionManager()

    @State private var volume: Double = 0.85
    @State private var jumpTrigger: Int = 0
    @State private var isPressingPTT = false
    @State private var isHappyPetting = false
    @State private var showOverlayCard = false
    @State private var cardDismissWorkItem: DispatchWorkItem?

    init() {
        let audio = RealtimeAudioManager()
        _audioManager = StateObject(wrappedValue: audio)
        _client = StateObject(wrappedValue: MuseWebSocketClient(audioManager: audio))
    }

    var body: some View {
        TabView {
            ZStack {
                Color.black.ignoresSafeArea()

                MuseAvatarView(
                    state: client.state,
                    inputPower: audioManager.inputPower,
                    outputPower: audioManager.outputPower,
                    jumpTrigger: jumpTrigger,
                    scaleBoost: 0.85 + volume * 0.25,
                    tiltX: motionManager.tiltX,
                    tiltY: motionManager.tiltY,
                    isHappyPetting: isHappyPetting,
                    shakeTrigger: motionManager.shakeTrigger
                )

                // Indicador ultra-discreto: aparece somente quando desconectado ou em estado ativo
                VStack {
                    if !client.isConnected || client.state != .idle {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(statusDotColor)
                                .frame(width: 5, height: 5)
                            Text(statusLabel)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .padding(.top, 2)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    Spacer()

                    // Card minimalista estilo Generative UI (aparece brevemente ao receber resposta)
                    if showOverlayCard, let latest = client.transcripts.last {
                        Text(latest.text)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .padding(.horizontal, 8)
                            .padding(.bottom, 4)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: client.state)
                .animation(.easeInOut(duration: 0.25), value: showOverlayCard)

                // Atalho nativo para Double Tap (Apple Watch Series 10 / watchOS 11+)
                if #available(watchOS 11.0, *) {
                    Button(action: handlePrimaryAction) {
                        EmptyView()
                    }
                    .buttonStyle(.plain)
                    .opacity(0.001)
                    .allowsHitTesting(false)
                    .handGestureShortcut(.primaryAction)
                }
            }
            .contentShape(Rectangle())
            .focusable(true)
            .digitalCrownRotation(
                $volume,
                from: 0.1,
                through: 1.0,
                by: 0.05,
                sensitivity: .medium,
                isContinuous: false,
                isHapticFeedbackEnabled: true
            )
            .onChange(of: volume) { _, newValue in
                audioManager.setVolume(newValue)
            }
            .onChange(of: client.transcripts) { _, newItems in
                guard !newItems.isEmpty else { return }
                presentTransientCard()
            }
            .onChange(of: motionManager.shakeTrigger) { _, _ in
                WKInterfaceDevice.current().play(.click)
            }
            .onTapGesture(count: 2) {
                triggerPetting()
            }
            .onTapGesture {
                handlePrimaryAction()
            }
            .onLongPressGesture(minimumDuration: 0.35) {
                isPressingPTT = true
                jumpTrigger += 1
                client.startListening()
            } onPressingChanged: { pressing in
                if !pressing && isPressingPTT {
                    isPressingPTT = false
                    client.stopListening()
                }
            }

            TranscriptView(items: client.transcripts)
        }
        .tabViewStyle(.page)
        .onAppear {
            audioManager.setVolume(volume)
            client.connect()
            motionManager.start()
        }
        .onDisappear {
            motionManager.stop()
            client.disconnect()
        }
    }

    private var statusDotColor: Color {
        if !client.isConnected { return .orange }
        switch client.state {
        case .idle:      return .green
        case .listening: return .mint
        case .thinking:  return .purple
        case .speaking:  return .cyan
        case .error:     return .red
        }
    }

    private var statusLabel: String {
        if !client.isConnected { return "Conectando" }
        switch client.state {
        case .idle:      return ""
        case .listening: return "Ouvindo"
        case .thinking:  return "Pensando"
        case .speaking:  return "Falando"
        case .error:     return "Reconectando"
        }
    }

    private func handlePrimaryAction() {
        jumpTrigger += 1
        switch client.state {
        case .idle, .error:
            client.startListening()
        case .listening:
            client.stopListening()
        case .thinking, .speaking:
            client.interrupt()
        }
    }

    private func triggerPetting() {
        guard client.state == .idle else { return }
        WKInterfaceDevice.current().play(.success)
        withAnimation(.easeInOut(duration: 0.2)) {
            isHappyPetting = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeInOut(duration: 0.3)) {
                isHappyPetting = false
            }
        }
    }

    private func presentTransientCard() {
        cardDismissWorkItem?.cancel()
        showOverlayCard = true
        let work = DispatchWorkItem {
            showOverlayCard = false
        }
        cardDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }
}
