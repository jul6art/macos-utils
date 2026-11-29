import FaceAnimation
import Foundation
import HoloRenderer

/// A bust on stage (spec, § 8.4): at each frame, its director's scene made the renderer's: the pose it holds, faded
/// in when it changes, and the gesture under way, its movie read on as it plays. Live, each gesture's movie is opened
/// ahead, off the main thread; filming a file, when it starts.
@MainActor
final class BustStage {
    let bust: Bust
    private var director: BustDirector
    private let live: Bool
    private var shownPose = 0
    /// The gesture under way, and its movie.
    private var playing: (gesture: Int, player: GesturePlayer?)?
    /// Each gesture's movie, opened ahead for its next time.
    private var prepared: [Int: GesturePlayer] = [:]

    init(bust: Bust, seed: UInt32, live: Bool) {
        self.bust = bust
        self.live = live
        director = BustDirector(
            poses: bust.poses.count,
            gestures: zip(bust.gesturePoses, bust.gestures).map { ($0, $1.duration) }, seed: seed)
        if live { bust.gestures.indices.forEach(prepare) }
    }

    /// The pose at rest: the renderer's model when the bust comes on.
    var restingPose: PortraitHead? { bust.poses.first }

    /// Advances by `dt` seconds; `aiVoiced`: the AI's voice sounds in this frame.
    func update(dt: Double, aiVoiced: Bool, renderer: HoloRenderer) {
        let scene = director.update(dt: dt, aiVoiced: aiVoiced)
        if scene.pose != shownPose, scene.pose < bust.poses.count {
            shownPose = scene.pose
            renderer.fade(to: bust.poses[scene.pose], glitch: false)
        }
        guard let index = scene.gesture, index < bust.gestures.count else {
            if let ended = playing {
                playing = nil
                prepare(ended.gesture)
            }
            renderer.gesture = nil
            return
        }
        if playing?.gesture != index { playing = (index, take(index)) }
        let gesture = bust.gestures[index]
        let frame = Gesture.frame(at: scene.gestureTime, frames: gesture.index.frames, fps: gesture.index.fps)
        guard let picture = playing?.player?.picture(frame.movie) else {
            renderer.gesture = nil
            return
        }
        renderer.gesture = GestureFrame(
            gesture: gesture, picture: picture, frame: frame.oneWay,
            weight: Gesture.weight(at: scene.gestureTime, duration: gesture.duration))
    }

    /// The gesture's movie from its start: the one opened ahead, or, filming, one opened now. Live, a movie not yet
    /// open leaves the gesture unseen, the pose's still in its place.
    private func take(_ index: Int) -> GesturePlayer? {
        if let player = prepared.removeValue(forKey: index) { return player }
        guard !live else { return nil }
        return try? GesturePlayer(gesture: bust.gestures[index], device: bust.device)
    }

    private func prepare(_ index: Int) {
        guard live, prepared[index] == nil else { return }
        let gesture = bust.gestures[index]
        let device = bust.device
        Task {
            let player = await Task.detached { try? GesturePlayer(gesture: gesture, device: device) }.value
            if let player, prepared[index] == nil { prepared[index] = player }
        }
    }
}
