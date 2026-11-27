import AVFoundation
import os

/// A sine-wave sidetone, gated in step with the LED. Short attack and release ramps
/// keep it from clicking. The gate is safe to flip from any thread.
public final class Sidetone: @unchecked Sendable {
    public var frequency: Double = 700
    public var volume: Float = 0.25 { didSet { engine.mainMixerNode.outputVolume = volume } }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let gateLock = OSAllocatedUnfairLock(initialState: false)
    private let enabledLock = NSLock()
    private var _isEnabled = false

    public init() {}

    /// Starts or stops the audio engine. While disabled, `setGate` does nothing audible.
    public var isEnabled: Bool {
        get { enabledLock.withLock { _isEnabled } }
        set {
            enabledLock.withLock {
                guard newValue != _isEnabled else { return }
                _isEnabled = newValue
                newValue ? start() : stop()
            }
        }
    }

    public func setGate(_ isOn: Bool) {
        gateLock.withLock { $0 = isOn }
    }

    private func start() {
        if source == nil {
            let format = engine.outputNode.inputFormat(forBus: 0)
            let sampleRate = format.sampleRate > 0 ? format.sampleRate : 48_000
            let ramp = Float(1 / (0.005 * sampleRate)) // 5 ms attack/release
            var phase = 0.0
            var level: Float = 0
            var gate = false
            let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
                guard let self else { return noErr }
                // Never block the audio thread: keep the last gate value if the lock is busy.
                if let current = self.gateLock.withLockIfAvailable({ $0 }) { gate = current }
                let step = 2 * Double.pi * self.frequency / sampleRate
                let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
                for frame in 0..<Int(frameCount) {
                    level = gate ? min(1, level + ramp) : max(0, level - ramp)
                    let sample = Float(sin(phase)) * level * 0.5
                    phase += step
                    if phase > 2 * .pi { phase -= 2 * .pi }
                    for buffer in buffers {
                        buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                    }
                }
                return noErr
            }
            let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: mono)
            engine.mainMixerNode.outputVolume = volume
            source = node
        }
        try? engine.start()
    }

    private func stop() {
        setGate(false)
        engine.pause()
    }
}
