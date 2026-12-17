import Foundation
import Combine
import AVFoundation

final class RealtimeAudioManager: ObservableObject {
    @Published var inputPower: Float = 0.0   // 0.0 ... 1.0
    @Published var outputPower: Float = 0.0  // 0.0 ... 1.0

    var onAudioChunk: ((Data) -> Void)?

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let targetSampleRate: Double = 16000
    private var isCapturing = false
    private var outputFormat: AVAudioFormat?
    private var playbackFormat: AVAudioFormat?
    private var pendingBuffers = 0
    private let playbackQueue = DispatchQueue(label: "com.musewatch.audio.playback")

    init() {
        setupSession()
        setupEngine()
    }

    private func setupSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            #if os(watchOS)
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [])
            #else
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth, .defaultToSpeaker])
            #endif
            try session.setActive(true)
        } catch {
            print("[Audio] Erro ao configurar AVAudioSession: \(error)")
        }
    }

    private func setupEngine() {
        let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: targetSampleRate, channels: 1, interleaved: true)
        outputFormat = format

        engine.attach(playerNode)
        if let playbackFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: targetSampleRate, channels: 1, interleaved: false) {
            self.playbackFormat = playbackFormat
            engine.connect(playerNode, to: engine.mainMixerNode, format: playbackFormat)
        }
    }

    func setVolume(_ volume: Double) {
        playerNode.volume = Float(max(0.0, min(1.0, volume)))
    }

    func startCapturing() {
        guard !isCapturing else { return }
        setupSession()

        let inputNode = engine.inputNode
        let hwFormat = inputNode.outputFormat(forBus: 0)
        guard let targetFormat = outputFormat,
              let converter = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: hwFormat) { [weak self] buffer, _ in
            guard let self else { return }

            let sampleRateRatio = self.targetSampleRate / max(hwFormat.sampleRate, 1.0)
            let frameCapacity = AVAudioFrameCount(Double(buffer.frameLength) * sampleRateRatio) + 1
            guard let convertedBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCapacity) else {
                return
            }

            var conversionError: NSError?
            var hasProvidedInput = false
            let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
                if hasProvidedInput {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                hasProvidedInput = true
                outStatus.pointee = .haveData
                return buffer
            }

            let status = converter.convert(to: convertedBuffer, error: &conversionError, withInputFrom: inputBlock)
            guard status != .error, conversionError == nil, convertedBuffer.frameLength > 0 else {
                return
            }

            if let int16ChannelData = convertedBuffer.int16ChannelData {
                let frameCount = Int(convertedBuffer.frameLength)
                let samples = int16ChannelData[0]
                let byteCount = frameCount * MemoryLayout<Int16>.size
                let data = Data(bytes: samples, count: byteCount)

                let rms = self.calculateRMS(int16Pointer: samples, count: frameCount)
                DispatchQueue.main.async {
                    self.inputPower = rms
                }

                self.onAudioChunk?(data)
            }
        }

        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            isCapturing = true
        } catch {
            print("[Audio] Erro ao iniciar AVAudioEngine para captura: \(error)")
            inputNode.removeTap(onBus: 0)
        }
    }

    func stopCapturing() {
        guard isCapturing else { return }
        engine.inputNode.removeTap(onBus: 0)
        isCapturing = false
        DispatchQueue.main.async {
            self.inputPower = 0.0
        }
    }

    func playAudioChunk(_ data: Data) {
        guard !data.isEmpty, let format = playbackFormat else { return }

        let sampleCount = data.count / MemoryLayout<Int16>.size
        guard sampleCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleCount)),
              let floatChannelData = buffer.floatChannelData else {
            return
        }

        buffer.frameLength = AVAudioFrameCount(sampleCount)
        let floatSamples = floatChannelData[0]

        var sumSquares: Float = 0.0
        data.withUnsafeBytes { rawBuffer in
            let int16Buffer = rawBuffer.bindMemory(to: Int16.self)
            for i in 0..<sampleCount {
                let normalized = Float(int16Buffer[i]) / Float(Int16.max)
                floatSamples[i] = normalized
                sumSquares += normalized * normalized
            }
        }

        let rms = min(1.0, sqrt(sumSquares / Float(sampleCount)) * 3.5)

        playbackQueue.async { [weak self] in
            guard let self else { return }

            do {
                if !self.engine.isRunning {
                    self.engine.prepare()
                    try self.engine.start()
                }
                if !self.playerNode.isPlaying {
                    self.playerNode.play()
                }
            } catch {
                print("[Audio] Erro ao iniciar reprodução: \(error)")
                return
            }

            self.pendingBuffers += 1
            DispatchQueue.main.async {
                self.outputPower = rms
            }

            self.playerNode.scheduleBuffer(buffer) { [weak self] in
                guard let self else { return }
                self.playbackQueue.async {
                    self.pendingBuffers = max(0, self.pendingBuffers - 1)
                    if self.pendingBuffers == 0 {
                        DispatchQueue.main.async {
                            self.outputPower = 0.0
                        }
                    }
                }
            }
        }
    }

    func stopPlayback() {
        playbackQueue.async { [weak self] in
            guard let self else { return }
            self.playerNode.stop()
            self.pendingBuffers = 0
            DispatchQueue.main.async {
                self.outputPower = 0.0
            }
        }
    }

    private func calculateRMS(int16Pointer: UnsafePointer<Int16>, count: Int) -> Float {
        guard count > 0 else { return 0.0 }
        var sumSquares: Float = 0.0
        for i in 0..<count {
            let sample = Float(int16Pointer[i]) / Float(Int16.max)
            sumSquares += sample * sample
        }
        let rms = sqrt(sumSquares / Float(count))
        return min(1.0, rms * 3.5)
    }
}
