import CoreAudio

/// Copies an app's sound to the output at a chosen volume. Runs on the audio thread:
/// no allocation, no locks, no Swift objects.
public enum GainMixer {
    public struct State {
        /// Where the volume is going, 0...1, and where it is.
        public var target: Float
        public var current: Float
        /// Set once any sound has come through.
        public var heard = false

        public init(gain: Float) {
            target = gain
            current = gain
        }
    }

    /// The app's sound is the last input buffer: the output device's own inputs, if any, come first.
    public static func render(_ input: UnsafePointer<AudioBufferList>, _ output: UnsafeMutablePointer<AudioBufferList>,
                              _ state: UnsafeMutablePointer<State>) {
        let outputs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outputs { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard inputs.count > 0 else { return }
        let source = inputs[inputs.count - 1]
        let channels = Int(source.mNumberChannels)
        guard channels > 0, let samples = source.mData?.assumingMemoryBound(to: Float.self) else { return }
        let frames = Int(source.mDataByteSize) / MemoryLayout<Float>.size / channels
        guard frames > 0 else { return }

        let from = state.pointee.current, to = state.pointee.target
        // Spread over the buffer: a jump in volume is heard as a click.
        let slope = (to - from) / Float(frames)
        var first = 0
        for buffer in outputs {
            let width = Int(buffer.mNumberChannels)
            guard width > 0, let out = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let count = min(frames, Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / width)
            // Left and right only; other speakers stay silent.
            for channel in 0..<width where first + channel < 2 {
                let pick = min(first + channel, channels - 1)
                for frame in 0..<count {
                    out[frame * width + channel] = samples[frame * channels + pick] * (from + slope * Float(frame))
                }
            }
            first += width
        }
        state.pointee.current = to
        if !state.pointee.heard {
            for i in 0..<(frames * channels) where samples[i] != 0 { state.pointee.heard = true; break }
        }
    }
}
