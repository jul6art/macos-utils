import Foundation
import Testing

@testable import VoiceAnalysis

@Suite("Reading the lips from the voice")
struct LipReaderTests {
    private static let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

    /// The app's own networks (Resources/Mouth): the one that hears 100 ms ahead, and the one that hears nothing ahead.
    private static let mouth = here.appending(path: "../../Resources/Mouth")
    private static let model = Result { try LipReader.Model(directory: mouth) }
    private static let now = Result { try LipReader.Model(directory: mouth, name: "lips-now") }

    /// tools/mouth/export.py's probe: a voice-like sound, and the mouth the training's code reads in it.
    private struct Probe: Decodable {
        let rate: Double
        let samples: String
        let mouth: [[Float]]
    }

    /// Each hop of `samples` through a reader, as the analysis feeds it, silence past the end: the mouth of
    /// every hop of the sound, in order.
    private static func read(_ samples: [Float], rate: Double, model: LipReader.Model) -> [[Float]] {
        let reader = LipReader(model: model, sampleRate: rate)
        let hop = Int((rate / 100).rounded())
        let hops = samples.count / hop
        let padded = samples + [Float](repeating: 0, count: reader.windowLength + hop * (model.ahead + 1))
        var mouths: [[Float]] = []
        padded.withUnsafeBufferPointer { buffer in
            for index in 0..<(hops + model.ahead) {
                if let mouth = reader.read(buffer.baseAddress! + index * hop) { mouths.append(mouth) }
            }
        }
        return mouths
    }

    /// A 120 Hz voice whose resonances glide, at any rate: the same sound, sampled as each device would.
    private static func voice(rate: Double, seconds: Double, gain: Float = 1) -> [Float] {
        (0..<Int(seconds * rate)).map { index in
            let time = Double(index) / rate
            let f1 = 550 + 250 * sin(2 * .pi * 1.7 * time)
            let f2 = 1600 + 600 * sin(2 * .pi * 1.1 * time + 1)
            var value = 0.0
            for harmonic in 1..<60 {
                let frequency = 120 * Double(harmonic)
                let resonance =
                    0.2 + 4 * exp(-pow((frequency - f1) / 160, 2)) + 3 * exp(-pow((frequency - f2) / 220, 2))
                    + 2 * exp(-pow((frequency - 2600) / 300, 2))
                value += sin(2 * .pi * frequency * time) / Double(harmonic) * resonance
            }
            for (frequency, phase) in breath { value += 0.008 * sin(2 * .pi * frequency * time + phase) }
            return Float(value * 0.08) * gain
        }
    }

    /// A breath under the voice, as a room or a throat always has: 200 tones from 60 Hz to 7.5 kHz, the same at
    /// every rate. Pure harmonics leave valleys no voice has, which the features' floor met at a different depth
    /// at each rate.
    private static let breath: [(Double, Double)] = (0..<200).map { index in
        let x = Double(index) / 199
        return (60 * pow(125, x) + 7 * sin(Double(index) * 12.9898), Double(index) * 2.399)
    }

    /// The largest gap, coordinate by coordinate, between two runs of mouths, from hop `from`.
    private static func gap(_ a: [[Float]], _ b: [[Float]], from: Int = 0) -> Float {
        zip(a, b).dropFirst(from).map { zip($0, $1).map { abs($0 - $1) }.max() ?? 0 }.max() ?? 0
    }

    @Test("The app reads the lips as the training's code does", arguments: ["lips", "lips-now"])
    func parity(_ name: String) throws {
        let model = try LipReader.Model(directory: Self.mouth, name: name)
        let probe = try JSONDecoder().decode(
            Probe.self, from: Data(contentsOf: Self.here.appending(path: "\(name)-probe.json")))
        let bytes = try #require(Data(base64Encoded: probe.samples))
        let samples = bytes.withUnsafeBytes {
            $0.bindMemory(to: Int16.self).map { Float(Int16(littleEndian: $0)) / 32768 }
        }
        let mouths = Self.read(samples, rate: probe.rate, model: model)
        #expect(mouths.count >= probe.mouth.count)
        #expect(mouths.first?.count == model.outputs)
        #expect(Self.gap(mouths, probe.mouth) < 0.001)
    }

    @Test("Heard as it is captured, a hop has its lips as soon as it is read; the other network's come 100 ms later")
    func now() throws {
        let analyzer = VoiceAnalyzer(sampleRate: 16_000, lips: try Self.model.get(), now: try Self.now.get())
        var hops: [(latest: VoiceFrame, behind: VoiceFrame?)] = []
        let voice = Self.voice(rate: 16_000, seconds: 1)
        var start = 0
        // As the capture hands it over, 10 ms at a time: each time, the hop just read, and the one 100 ms before.
        while start + 160 <= voice.count {
            voice.withUnsafeBufferPointer { analyzer.append(UnsafeBufferPointer(rebasing: $0[start..<start + 160])) }
            start += 160
            if let latest = analyzer.frame(atHop: analyzer.latestHop) {
                hops.append((latest, analyzer.frame(atHop: analyzer.latestHop - 10)))
            }
        }
        #expect(hops.count > 80)
        #expect(hops.allSatisfy { $0.latest.mouthNow.count == 6 && $0.latest.mouth.isEmpty })
        #expect(hops.dropFirst(10).allSatisfy { $0.behind?.mouth.count == 6 })
    }

    @Test("The network that hears nothing ahead reads the lips as the other does, a little less surely")
    func nowFollows() throws {
        let voice = Self.voice(rate: 16_000, seconds: 3)
        let ahead = Self.read(voice, rate: 16_000, model: try Self.model.get()).map { Double($0[0]) }
        let now = Self.read(voice, rate: 16_000, model: try Self.now.get()).map { Double($0[0]) }
        let count = min(ahead.count, now.count) - 50
        let (a, b) = (Array(ahead[50..<50 + count]), Array(now[50..<50 + count]))
        let (ma, mb) = (a.reduce(0, +) / Double(count), b.reduce(0, +) / Double(count))
        let covariance = zip(a, b).map { ($0 - ma) * ($1 - mb) }.reduce(0, +)
        let spread = sqrt(a.map { ($0 - ma) * ($0 - ma) }.reduce(0, +) * b.map { ($0 - mb) * ($0 - mb) }.reduce(0, +))
        #expect(covariance / spread > 0.8)
    }

    @Test("Every sample rate hears the same voice", arguments: [44_100.0, 48_000.0])
    func sampleRates(_ rate: Double) throws {
        let model = try Self.model.get()
        let reference = Self.read(Self.voice(rate: 16_000, seconds: 1), rate: 16_000, model: model)
        let other = Self.read(Self.voice(rate: rate, seconds: 1), rate: rate, model: model)
        #expect(Self.gap(reference, other) < 0.3)
    }

    @Test("A voice read wide open is brought back to the people's mouth as they speak")
    func recentred() throws {
        let model = try Self.model.get()
        // The test's voice, which the network reads far more open than people speak, for eight seconds: over the
        // last two, its mouth sits where theirs does on average.
        let mouths = Self.read(Self.voice(rate: 16_000, seconds: 8), rate: 16_000, model: model)
        let last = mouths.suffix(200).map { Double($0[0]) }
        let mean = last.reduce(0, +) / Double(last.count)
        #expect(abs(mean - model.voice.mean[0]) < 0.3)
        #expect(abs(Double(mouths[20][0]) - model.voice.mean[0]) > 1)
    }

    @Test("A louder voice opens the mouth alike, once its level is known")
    func louder() throws {
        let model = try Self.model.get()
        // Both above a voice's usual level, where the level starts: it rises to theirs within a fifth of a second
        // (a quieter voice's, it falls to in seconds), and from half a second on, the mouths are the same.
        let loud = Self.read(Self.voice(rate: 16_000, seconds: 1.5, gain: 2), rate: 16_000, model: model)
        let louder = Self.read(Self.voice(rate: 16_000, seconds: 1.5, gain: 4), rate: 16_000, model: model)
        #expect(Self.gap(loud, louder, from: 50) < 0.15)
    }
}
