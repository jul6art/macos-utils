import Shared

/// Who directs a bust (spec, § 8.4): which pose it holds, and when it makes a gesture.
///
/// - The first pose is the bust at rest: it holds it almost all the time. Once an hour, between two phrases or in
///   silence, it takes another for a minute, then comes back to rest the same way.
/// - In silence, now and then, it makes one of its pose's gestures, which come back to the pose; a pose without any
///   holds still.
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

    /// A pause this long ends a phrase: a sentence's, not a comma's. A pose changes only past it, never inside one.
    public static let phraseEnd = 0.35
    /// How long the bust holds its pose at rest before taking another, in seconds: an hour.
    public static let restFor = 3600.0
    /// How long it holds the other pose before coming back to rest: a minute.
    public static let awayFor = 60.0
    /// The silence before a gesture.
    public static let quietBeforeGesture = 2.0
    /// Between two gestures, in seconds of silence.
    static let quietGap = 15.0...30.0
    /// A new pose fades in (the renderer's fade, 0.6 s): no gesture starts before it has settled.
    public static let settle = 1.0

    private let poseCount: Int
    private let gestures: [(pose: Int, duration: Double)]
    private var random: Mulberry32
    private var scene = Scene(pose: 0, gesture: nil, gestureTime: 0)
    private var time = 0.0
    private var poseSince = 0.0
    private var lastVoice = -Double.infinity
    /// The next gesture, at the earliest.
    private var nextQuiet: Double
    private var lastGesture: Int?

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
        if aiVoiced { lastVoice = time }
        if let gesture = scene.gesture {
            scene.gestureTime += dt
            if scene.gestureTime < gestures[gesture].duration { return scene }
            scene.gesture = nil
            scene.gestureTime = 0
            nextQuiet = time + gap()
            // Back on its still: nothing else in the frame where it ends.
            return scene
        }
        let silent = time - lastVoice
        guard silent >= Self.phraseEnd else { return scene }
        // Between two phrases, or in silence: away from rest once its hour is up, back once its minute is.
        if turn() {
            // The pose of its minute shows its gesture once it has settled.
            if scene.pose != 0 { nextQuiet = min(nextQuiet, time + Self.settle) }
            return scene
        }
        guard silent >= Self.quietBeforeGesture, time >= nextQuiet, time - poseSince >= Self.settle else {
            return scene
        }
        let own = gestures.indices.filter { gestures[$0].pose == scene.pose }
        guard !own.isEmpty else { return scene }
        let fresh = own.count > 1 ? own.filter { $0 != lastGesture } : own
        let gesture = fresh[min(Int(random.next() * Double(fresh.count)), fresh.count - 1)]
        scene.gesture = gesture
        scene.gestureTime = 0
        lastGesture = gesture
        return scene
    }

    /// Takes another pose when the one held has had its time: one of the others, at random, after the rest's hour;
    /// the rest again after another's minute. Whether it did.
    private mutating func turn() -> Bool {
        let held = time - poseSince
        if scene.pose == 0 {
            guard poseCount > 1, held >= Self.restFor else { return false }
            scene.pose = 1 + min(Int(random.next() * Double(poseCount - 1)), poseCount - 2)
        } else {
            guard held >= Self.awayFor else { return false }
            scene.pose = 0
        }
        poseSince = time
        return true
    }

    private mutating func gap() -> Double {
        Self.quietGap.lowerBound + random.next() * (Self.quietGap.upperBound - Self.quietGap.lowerBound)
    }
}
