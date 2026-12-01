import Foundation
import AVFoundation

/// Procedural focus sounds (no copyrighted audio). Brown / pink noise and rain are generated with AVAudioEngine;
/// Forest (birds) and Lo-fi play bundled loops if present (Sounds/birds.m4a, Sounds/lofi.m4a).
final class SoundEngine {
    static let shared = SoundEngine()

    private(set) var current: FocusSound = .off
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var isPaused = false

    func play(_ sound: FocusSound, volume: Double) {
        stop()
        current = sound
        guard sound != .off, sound.isAvailable else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        if let fileName = sound.fileName {
            guard let url = Bundle.main.url(forResource: fileName, withExtension: "m4a"),
                  let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return }
            try? file.read(into: buffer)
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            player = node
        } else {
            let kind: NoiseGenerator.Kind = sound == .brown ? .brown : (sound == .pink ? .pink : .rain)
            let source = Self.makeSourceNode(kind: kind)
            engine.attach(source)
            engine.connect(source, to: engine.mainMixerNode, format: format)
        }
        engine.mainMixerNode.outputVolume = Float(max(0, min(1, volume)))
        do {
            try engine.start()
            player?.play()
            self.engine = engine
        } catch {
            self.engine = nil
        }
    }

    func setVolume(_ volume: Double) {
        engine?.mainMixerNode.outputVolume = Float(max(0, min(1, volume)))
    }

    func pause() {
        guard let engine, !isPaused else { return }
        engine.pause()
        isPaused = true
    }

    func resume() {
        guard let engine, isPaused else { return }
        try? engine.start()
        player?.play()
        isPaused = false
    }

    func stop() {
        player?.stop()
        engine?.stop()
        engine = nil
        player = nil
        isPaused = false
        current = .off
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    /// Built in a nonisolated context so the render block isn't MainActor-isolated (it runs on the audio thread).
    nonisolated static func makeSourceNode(kind: NoiseGenerator.Kind) -> AVAudioSourceNode {
        let generator = NoiseGenerator(kind: kind)
        return AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let sample = generator.next()
                for buffer in buffers {
                    let ptr = UnsafeMutableBufferPointer<Float>(buffer)
                    if frame < ptr.count { ptr[frame] = sample }
                }
            }
            return noErr
        }
    }
}

/// Real-time noise generator. Only touched from the audio render thread.
nonisolated final class NoiseGenerator: @unchecked Sendable {
    enum Kind { case brown, pink, rain }

    private let kind: Kind
    private var brown: Float = 0
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0
    private var low: Float = 0
    private var drop: Float = 0
    private var dropDecay: Float = 0.995
    private var seed: UInt32 = 22_222

    init(kind: Kind) { self.kind = kind }

    @inline(__always) private func white() -> Float {
        // xorshift32: fast, allocation-free.
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Float(seed) / Float(UInt32.max) * 2 - 1
    }

    @inline(__always) private func pinkSample() -> Float {
        let w = white()
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        let p = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362
        b6 = w * 0.115926
        return p * 0.11
    }

    func next() -> Float {
        switch kind {
        case .brown:
            brown = (brown + 0.02 * white()) / 1.02
            return brown * 3.2
        case .pink:
            return pinkSample()
        case .rain:
            // Soft, low-passed bed + random droplet transients.
            low += 0.18 * (pinkSample() - low)
            if drop < 0.002, white() > 0.9993 {
                drop = 0.25 + 0.35 * abs(white())
                dropDecay = 0.990 + 0.008 * abs(white())
            }
            drop *= dropDecay
            return low * 0.8 + drop * white() * 0.6
        }
    }
}
