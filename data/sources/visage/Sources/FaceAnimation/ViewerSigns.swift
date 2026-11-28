import Foundation

/// The person's smile, as the camera sees it (spec, § 7.1, point 7): their mouth against its own rest. Each
/// face is different, so the rest is learnt, slowly, while they do not smile; a smile widens the mouth and
/// lifts its corners. Fed ten times a second.
public struct SmileReader: Sendable {
    /// Whether they smile now.
    public private(set) var smiling = false
    private var restWidth: Float?
    private var restLift: Float = 0
    /// How many readings the smile has lasted.
    private var held = 0

    /// A smile held longer than this, in readings (six seconds), is the person's mouth at rest after all: a head
    /// come closer or turned, a word held. Read as a smile for good, it was never learnt as the rest again, and
    /// the face smiled back, teeth showing, without end (2026-11-29).
    public static let longest = 60

    public init() {}

    /// `width`: the mouth's width over the face's; `lift`: how far its corners stand above the lips' middle,
    /// over the face's height (Vision's landmarks, y up).
    public mutating func read(width: Float, lift: Float) -> Bool {
        guard let rest = restWidth else {
            restWidth = width
            restLift = lift
            return false
        }
        let wider = width / max(rest, 1e-3)
        if smiling {
            held += 1
            if held >= Self.longest {
                restWidth = width
                restLift = lift
                smiling = false
                held = 0
                return false
            }
            smiling = wider > 1.04
        } else {
            smiling = wider > 1.08 && lift > restLift + 0.005
            held = 0
        }
        if !smiling {
            // About five seconds of memory: a face that relaxes, a head that comes closer.
            restWidth = rest + (width - rest) * 0.02
            restLift += (lift - restLift) * 0.02
        }
        return smiling
    }
}

/// A sign of the hand, as the camera sees it: an open hand raised, held a moment, half the readings of the
/// last six enough (a hand waving blurs). Once seen, the next one counts only a few seconds later.
public struct WaveReader: Sendable {
    private var recent: [Bool] = []
    private var quietUntil: Double = -1

    public init() {}

    /// `raised`: an open hand raised in this reading. True once, when the sign is made.
    public mutating func read(raised: Bool, time: Double) -> Bool {
        recent.append(raised)
        if recent.count > 6 { recent.removeFirst() }
        guard time >= quietUntil, recent.filter({ $0 }).count >= 3 else { return false }
        quietUntil = time + 4
        recent.removeAll()
        return true
    }
}
