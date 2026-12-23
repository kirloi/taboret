import CoreAudio
import Testing
@testable import TaboretKit

@Suite struct GainMixerTests {
    /// Runs one buffer of 4 stereo frames through, to an output with `width` channels.
    private func run(_ samples: [Float], from: Float, to: Float, width: Int) -> (out: [Float], state: GainMixer.State) {
        var input = samples, output = [Float](repeating: 9, count: samples.count / 2 * width)
        var state = GainMixer.State(gain: from)
        state.target = to
        input.withUnsafeMutableBytes { i in
            output.withUnsafeMutableBytes { o in
                var a = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(i.count), mData: i.baseAddress))
                var b = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: UInt32(width), mDataByteSize: UInt32(o.count), mData: o.baseAddress))
                GainMixer.render(&a, &b, &state)
            }
        }
        return (output, state)
    }

    @Test func fullVolumeIsUntouched() {
        let sound: [Float] = [0.1, -0.1, 0.2, -0.2, 0.3, -0.3, 0.4, -0.4]
        #expect(run(sound, from: 1, to: 1, width: 2).out == sound)
    }

    @Test func zeroIsSilenceAndRampsNeverJump() {
        let ones = [Float](repeating: 1, count: 8)
        #expect(run(ones, from: 0, to: 0, width: 2).out.allSatisfy { $0 == 0 })
        let fade = run(ones, from: 1, to: 0, width: 2)
        #expect(fade.out == [1, 1, 0.75, 0.75, 0.5, 0.5, 0.25, 0.25])
        #expect(fade.state.current == 0 && fade.state.heard)
    }

    @Test func extraSpeakersStaySilentAndSilenceIsNotHeard() {
        let out = run([Float](repeating: 1, count: 8), from: 1, to: 1, width: 4).out
        #expect(Array(out.prefix(4)) == [1, 1, 0, 0])
        #expect(!run([Float](repeating: 0, count: 8), from: 1, to: 1, width: 2).state.heard)
    }
}
