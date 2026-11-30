import Accelerate
import Foundation

/// The lips, read from the voice by a small network learnt from people speaking (spec, § 7.1, point 2;
/// tools/mouth): every 10 ms, where the mouth stands among the key mouths, as coordinates in the speaking
/// mouth's main modes. The rules that turned formants into shapes gave a mouth that only opened and shut;
/// learnt from real lips, it spreads, rounds, presses and opens as theirs did.
///
/// In: the voice's log-mel spectrum, 80 bands from 50 Hz to 7.6 kHz, 25 ms windows every 10 ms, its power over the
/// window's energy and the transform's length (no sample rate changes it), less the voice's level, then the
/// corpus' mean and spread per band. The level, as one knows it live: it rises with the loud frames and falls
/// slowly, the silences leaving it be (`Model.Level`; the training's own, tools/mouth/mouthlib.py). Never below
/// the quietest the corpus got (`Model.floor`): a synthetic voice falls as silent as no room ever is, and the
/// network, which never heard such a silence, left the mouth open in it.
///
/// Out: each voice's mouth recentred on the people's (`Model.Voice`). The network reads how a mouth moves better
/// than where it sits: some voices it read wide open throughout.
/// The network: four dilated convolutions and a head; each output sees 500 ms of the past and 100 ms ahead, so
/// it comes 100 ms after its hop. No model runtime: a few matrix products a hop, on any Mac. A sound heard as it is
/// captured (Siri's, a voice mode's) leaves no 100 ms to hear past it: a second network, trained on the same lips,
/// hears 600 ms of the past and nothing ahead (`now`), its mouth there with its hop.
public final class LipReader {
    /// The network's weights and the features' constants (Resources/Mouth/lips.json, lips.bin; lips-now.*).
    public struct Model: Sendable {
        public let bands: Int
        public let channels: Int
        public let kernel: Int
        public let dilations: [Int]
        public let past: Int
        public let ahead: Int
        public let outputs: Int
        public let level: Level
        public let voice: Voice
        /// Per band, against the level: the corpus' quietest (its 1st percentile).
        let floor: [Float]
        let mean: [Float]
        let spread: [Float]
        /// Per layer: weights [out][in × kernel], biases [out].
        let layers: [(weights: [Float], biases: [Float], inputs: Int)]
        let head: (weights: [Float], biases: [Float])

        /// The voice's level: from `start`, a voice's usual level, it rises toward the louder frames in `rise`
        /// seconds and falls toward the quieter ones in `fall`; a frame more than `gate` below it is a silence and
        /// leaves it be. In nats of the mean log-mel.
        public struct Level: Decodable, Sendable {
            public let start, gate, rise, fall: Double
        }

        /// The people's mean mouth as they speak (`mean`, in the outputs' coordinates); a voice's own is followed
        /// over its spoken hops in `time` seconds, and brought back onto it.
        public struct Voice: Decodable, Sendable {
            public let mean: [Double]
            public let time: Double
        }

        struct Header: Decodable {
            let bands, channels, kernel, past, ahead, outputs: Int
            let dilations: [Int]
            let level: Level
            let floor: [Float]
            let voice: Voice
        }

        /// Reads `name`.json and `name`.bin in `directory`.
        public init(directory: URL, name: String = "lips") throws {
            let header = try JSONDecoder().decode(
                Header.self, from: Data(contentsOf: directory.appending(path: "\(name).json")))
            let data = try Data(contentsOf: directory.appending(path: "\(name).bin"))
            var floats = [Float](repeating: 0, count: data.count / 4)
            _ = floats.withUnsafeMutableBytes { data.copyBytes(to: $0) }
            var at = 0
            func take(_ count: Int) throws -> [Float] {
                guard at + count <= floats.count else { throw CocoaError(.fileReadCorruptFile) }
                defer { at += count }
                return Array(floats[at..<at + count])
            }
            bands = header.bands
            channels = header.channels
            kernel = header.kernel
            dilations = header.dilations
            past = header.past
            ahead = header.ahead
            outputs = header.outputs
            level = header.level
            guard header.floor.count == header.bands, header.voice.mean.count == header.outputs else {
                throw CocoaError(.fileReadCorruptFile)
            }
            voice = header.voice
            floor = header.floor
            mean = try take(bands)
            spread = try take(bands)
            var layers: [(weights: [Float], biases: [Float], inputs: Int)] = []
            var inputs = bands
            for _ in dilations {
                layers.append((try take(header.channels * inputs * header.kernel), try take(header.channels), inputs))
                inputs = header.channels
            }
            self.layers = layers
            head = (try take(header.outputs * header.channels), try take(header.outputs))
            guard at == floats.count else { throw CocoaError(.fileReadCorruptFile) }
        }
    }

    /// The model the analyses use; the app sets it at launch, from its resources.
    nonisolated(unsafe) public static var model: Model?
    /// The model that hears nothing ahead (lips-now), for a sound heard as it is captured; set with `model`.
    nonisolated(unsafe) public static var now: Model?

    private let model: Model
    private let sampleRate: Double
    private let window: Int
    private let fftSize: Int
    private let log2Size: vDSP_Length
    private let setup: FFTSetup
    private let hann: [Float]
    /// The power's scale: one over the window's energy and the transform's length.
    private let powerScale: Float
    private let bank: [Float]
    private let bins: Int
    private var windowed: [Float]
    private var real: [Float]
    private var imaginary: [Float]
    private var power: [Float]
    private var mel: [Float]
    /// The voice's level so far (`Model.Level`), and how far it moves toward a frame, rising and falling.
    private var level: Double
    private let rise: Double
    private let fall: Double
    /// The voice's own mean mouth so far, how far it moves towards a spoken hop's, and whether the last hops were
    /// spoken, newest last: a mouth comes `ahead` hops after its own.
    private var voiceMean: [Double]
    private let voicePace: Double
    private var spoken: [Bool] = []
    /// Each layer's recent outputs, newest last: as many as the next layer reaches back.
    private var history: [[[Float]]]
    private var started = false

    public init(model: Model, sampleRate: Double) {
        self.model = model
        self.sampleRate = sampleRate
        let length = Int((0.025 * sampleRate).rounded())
        window = length
        var size = 1
        while size < length { size *= 2 }
        fftSize = size
        log2Size = vDSP_Length(log2(Double(size)))
        setup = vDSP_create_fftsetup(log2Size, FFTRadix(kFFTRadix2))!
        // numpy's hanning(N + 1) without its last point.
        hann = (0..<length).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(length))) }
        powerScale = 1 / (hann.reduce(0) { $0 + $1 * $1 } * Float(size))
        level = model.level.start
        rise = 1 - exp(-0.01 / model.level.rise)
        fall = 1 - exp(-0.01 / model.level.fall)
        voiceMean = model.voice.mean
        voicePace = 1 - exp(-0.01 / model.voice.time)
        bins = size / 2 + 1
        bank = Self.melBank(bands: model.bands, bins: bins, fftSize: size, sampleRate: sampleRate)
        windowed = [Float](repeating: 0, count: size)
        real = [Float](repeating: 0, count: size / 2)
        imaginary = [Float](repeating: 0, count: size / 2)
        power = [Float](repeating: 0, count: size / 2 + 1)
        mel = [Float](repeating: 0, count: model.bands)
        // Inputs kept for the first layer, then each layer's outputs for the next: (kernel - 1) × dilation + 1.
        history = model.dilations.map { _ in [] }
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
    }

    /// How many samples a hop's window spans from its start.
    public var windowLength: Int { window }

    /// How many hops late a mouth comes: the network hears that far past it.
    public var ahead: Int { model.ahead }

    /// Triangles on the mel scale, in Hz, over this rate's bins: [band][bin].
    static func melBank(bands: Int, bins: Int, fftSize: Int, sampleRate: Double) -> [Float] {
        func mel(_ hz: Double) -> Double { 2595 * log10(1 + hz / 700) }
        func hz(_ mel: Double) -> Double { 700 * (pow(10, mel / 2595) - 1) }
        let low = mel(50), high = mel(7600)
        let edges = (0..<(bands + 2)).map { hz(low + (high - low) * Double($0) / Double(bands + 1)) }
        var bank = [Float](repeating: 0, count: bands * bins)
        for band in 0..<bands {
            let (lo, mid, hi) = (edges[band], edges[band + 1], edges[band + 2])
            for bin in 0..<bins {
                let f = Double(bin) * sampleRate / Double(fftSize)
                let value = min((f - lo) / (mid - lo), (hi - f) / (hi - mid))
                bank[band * bins + bin] = Float(max(0, value))
            }
        }
        return bank
    }

    /// The hop starting at `samples` (its window: `windowLength` samples). Returns the mouth of the hop
    /// `ahead` hops before this one, once there is one: `model.outputs` coordinates.
    public func read(_ samples: UnsafePointer<Float>) -> [Float]? {
        // Spectrum: Hann, zero-padded FFT, power.
        for index in 0..<fftSize { windowed[index] = index < window ? samples[index] * hann[index] : 0 }
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                windowed.withUnsafeBufferPointer { input in
                    input.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: fftSize / 2) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(fftSize / 2))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2Size, FFTDirection(FFT_FORWARD))
                // zrip: twice the transform; the DC in real[0], the Nyquist in imaginary[0].
                let n = fftSize / 2
                power[0] = (split.realp[0] / 2) * (split.realp[0] / 2) * powerScale
                power[n] = (split.imagp[0] / 2) * (split.imagp[0] / 2) * powerScale
                for bin in 1..<n {
                    let re = split.realp[bin] / 2, im = split.imagp[bin] / 2
                    power[bin] = (re * re + im * im) * powerScale
                }
            }
        }
        // Mel, log; the level.
        mel = Self.multiply(bank, power, rows: model.bands)
        var energy: Double = 0
        for band in 0..<model.bands {
            mel[band] = log(mel[band] + 1e-12)
            energy += Double(mel[band])
        }
        energy /= Double(model.bands)
        if energy > level - model.level.gate { level += (energy > level ? rise : fall) * (energy - level) }
        spoken.append(energy > level - model.level.gate)
        if spoken.count > model.ahead + 1 { spoken.removeFirst() }
        let shift = Float(level)
        var input = [Float](repeating: 0, count: model.bands)
        for band in 0..<model.bands {
            input[band] = (max(mel[band] - shift, model.floor[band]) - model.mean[band]) / model.spread[band]
        }
        // The network, one step: the first hop stands in for the past before it.
        if !started {
            started = true
            for _ in 0..<model.past { _ = push(input) }
        }
        guard let mouth = push(input) else { return nil }
        return recentred(mouth, spoken: spoken.count > model.ahead ? spoken[0] : false)
    }

    /// The mouth brought onto the people's, the voice's own mean followed if its hop was spoken (`Model.Voice`).
    private func recentred(_ mouth: [Float], spoken: Bool) -> [Float] {
        var out = mouth
        for index in 0..<mouth.count {
            if spoken { voiceMean[index] += voicePace * (Double(mouth[index]) - voiceMean[index]) }
            out[index] = Float(Double(mouth[index]) - voiceMean[index] + model.voice.mean[index])
        }
        return out
    }

    /// One input into the first layer; each layer computes its new output once it has its reach.
    private func push(_ input: [Float]) -> [Float]? {
        var current = input
        for (index, layer) in model.layers.enumerated() {
            let dilation = model.dilations[index]
            let reach = dilation * (model.kernel - 1) + 1
            history[index].append(current)
            if history[index].count > reach { history[index].removeFirst() }
            guard history[index].count == reach else { return nil }
            // [in × kernel], as PyTorch lays a Conv1d's weights: channel by channel, its taps in time.
            var gathered = [Float](repeating: 0, count: layer.inputs * model.kernel)
            for tap in 0..<model.kernel {
                let row = history[index][tap * dilation]
                for channel in 0..<layer.inputs { gathered[channel * model.kernel + tap] = row[channel] }
            }
            var output = Self.multiply(layer.weights, gathered, rows: model.channels, adding: layer.biases)
            // GELU, exact.
            for channel in 0..<output.count {
                let x = output[channel]
                output[channel] = 0.5 * x * (1 + erf(x / 1.414_213_6))
            }
            current = output
        }
        return Self.multiply(model.head.weights, current, rows: model.outputs, adding: model.head.biases)
    }

    /// `matrix` (`rows` rows, laid row after row) times `vector`, plus `offset`.
    static func multiply(_ matrix: [Float], _ vector: [Float], rows: Int, adding offset: [Float]? = nil) -> [Float] {
        var product = [Float](repeating: 0, count: rows)
        vDSP_mmul(matrix, 1, vector, 1, &product, 1, vDSP_Length(rows), 1, vDSP_Length(vector.count))
        if let offset { vDSP_vadd(product, 1, offset, 1, &product, 1, vDSP_Length(rows)) }
        return product
    }
}
