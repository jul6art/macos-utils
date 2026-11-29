import Shared

/// Who directs a bust (spec, § 8.4): which pose it holds, and when it makes a gesture.
///
/// - A pose holds a phrase or more: when the AI's voice pauses at a phrase's end, the bust takes another pose, once
///   it has held this one long enough.
/// - In silence, now and then, it makes one of its pose's gestures; a pose without any, or one that has just made
///   one, may give way to another pose that has some.
/// - A gesture plays to its end, whatever the voice does: the face speaks on it. Nothing changes under it.
///
/// Seeded: the same seed gives the same scenes, which the tests rely on.
public struct BustDirector {
    public struct Scene: Equatable, Sendable {
        /// The pose held, its place among the bust's poses.
        public var pose: Int
        /// The gesture under way, its place among the bust's gestures, and how far into it, in seconds.
        public var gesture: Int?
        public var gestureTime: Double
    }

    /// A pause this long ends a phrase: a sentence's, not a comma's.
    public static let phraseEnd = 0.35
    /// A phrase voiced this long at least earns another pose at its end: not a mere "yes".
    public static let shortestPhrase = 0.8
    /// A pose holds this long at least: the bust does not fidget.
    public static let shortestPose = 4.0
    /// The silence before a gesture.
    public static let quietBeforeGesture = 2.0
    /// Between two moments in silence, in seconds.
    static let quietGap = 4.0...9.0
    /// A new pose fades in (the renderer's fade, 0.6 s): no gesture starts before it has settled.
    public static let settle = 1.0

    private let poseCount: Int
    private let gestures: [(pose: Int, duration: Double)]
    private var random: Mulberry32
    private var scene = Scene(pose: 0, gesture: nil, gestureTime: 0)
    private var time = 0.0
    private var poseSince = 0.0
    private var lastVoice = -Double.infinity
    /// How long the phrase under way has been voiced.
    private var phraseVoiced = 0.0
    /// The next moment in silence, at the earliest.
    private var nextQuiet: Double
    private var lastGesture: Int?
    /// Whether the last moment in silence was a gesture: the next may be a pose.
    private var gestured = false

    /// `poses`: how many the bust has, the first at rest; `gestures`: each one's pose and duration.
    public init(poses: Int, gestures: [(pose: Int, duration: Double)], seed: UInt32) {
        poseCount = max(poses, 1)
        self.gestures = gestures.filter { $0.pose < max(poses, 1) }
        random = Mulberry32(seed: seed)
        nextQuiet = Self.quietBeforeGesture + random.next() * 3
    }

    /// Advances by `dt` seconds; `aiVoiced`: the AI's voice sounds in this frame.
    public mutating func update(dt: Double, aiVoiced: Bool) -> Scene {
        time += dt
        if aiVoiced {
            if time - lastVoice > Self.phraseEnd { phraseVoiced = 0 }
            phraseVoiced += dt
            lastVoice = time
        }
        if let gesture = scene.gesture {
            scene.gestureTime += dt
            if scene.gestureTime < gestures[gesture].duration { return scene }
            scene.gesture = nil
            scene.gestureTime = 0
            nextQuiet = time + gap()
        }
        let silent = time - lastVoice
        let held = time - poseSince
        // A phrase has ended: another pose, if this one has held.
        if silent >= Self.phraseEnd, phraseVoiced > 0 {
            if phraseVoiced >= Self.shortestPhrase, held >= Self.shortestPose { take(Array(0..<poseCount)) }
            phraseVoiced = 0
            return scene
        }
        guard silent >= Self.quietBeforeGesture, time >= nextQuiet, held >= Self.settle else { return scene }
        let own = gestures.indices.filter { gestures[$0].pose == scene.pose }
        let moving = Set(gestures.map(\.pose)).filter { $0 != scene.pose }.sorted()
        if !own.isEmpty, !gestured || moving.isEmpty || random.next() < 0.5 {
            let fresh = own.count > 1 ? own.filter { $0 != lastGesture } : own
            let gesture = fresh[min(Int(random.next() * Double(fresh.count)), fresh.count - 1)]
            scene.gesture = gesture
            scene.gestureTime = 0
            lastGesture = gesture
            gestured = true
        } else if !moving.isEmpty, held >= Self.shortestPose {
            // A pose that has gestures: one follows once it has settled.
            take(moving)
            gestured = false
            nextQuiet = time + Self.settle
        } else if held >= Self.shortestPose {
            take(Array(0..<poseCount))
            nextQuiet = time + gap()
        }
        return scene
    }

    /// Another pose than the one held, at random among `poses`.
    private mutating func take(_ poses: [Int]) {
        let others = poses.filter { $0 != scene.pose }
        guard !others.isEmpty else { return }
        scene.pose = others[min(Int(random.next() * Double(others.count)), others.count - 1)]
        poseSince = time
    }

    private mutating func gap() -> Double {
        Self.quietGap.lowerBound + random.next() * (Self.quietGap.upperBound - Self.quietGap.lowerBound)
    }
}
