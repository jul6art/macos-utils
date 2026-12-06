import AppKit
import AudioSource
import HoloRenderer
import Observation
import Shared

/// One face on the desktop (spec, § 9.3): its AI, its head, its hologram and its window. Several can run at
/// once, each with an AI of its own (Claude Desktop in one, Siri in another), never the same twice. The
/// sync, the camera and the microphone are shared by all of them.
@MainActor
@Observable
final class FaceSlot: Identifiable {
    /// "main" for the first face, the one Visage had before there could be several: its window keeps its
    /// place.
    let id: String
    let connection: Connection

    /// The AI to reconnect to at launch: a known app's id, or another app's bundle ID.
    var source: String? {
        didSet { changed() }
    }
    /// The face shown: one of FaceLibrary's, or its point head. A new one is read off the main thread, then
    /// fades in over the old one, even while it speaks.
    var faceID: String {
        didSet {
            changed()
            // Only a bust coming or going changes the window's shape: one sized by hand keeps its size.
            if (bust && FaceLibrary.hasBust(oldValue)) != showsBust { window.resize(scale: faceScale, bust: showsBust) }
            loadFace()
        }
    }
    /// The face with its upper body, when it has one (spec, § 8.4): its poses, a gesture now and then.
    var bust: Bool {
        didSet {
            changed()
            guard (oldValue && FaceLibrary.hasBust(faceID)) != showsBust else { return }
            window.resize(scale: faceScale, bust: showsBust)
            loadFace()
        }
    }
    /// From the hologram of points (0) to the face as real as its model allows (1), spec § 8.3.
    var realism: Double {
        didSet { changed() }
    }
    /// The face's size, from 0.5 to 2 times the default window.
    var faceScale: Double {
        didSet {
            changed()
            window.resize(scale: faceScale, bust: showsBust)
        }
    }
    /// The hologram's colour and layers (spec, § 8.2, § 9.2).
    var holoColour: HoloColour {
        didSet { changed() }
    }
    var halo: Double {
        didSet { changed() }
    }
    var scanlines: Double {
        didSet { changed() }
    }
    var projector: Bool {
        didSet { changed() }
    }
    var glitches: Bool {
        didSet { changed() }
    }
    var windowMode: WindowMode {
        didSet {
            changed()
            window.apply(windowMode)
        }
    }
    /// A night behind the face, in either window mode (spec, § 9.4): on a pale or busy desktop, the
    /// hologram's fine light was lost.
    var backdrop: Backdrop {
        didSet { changed() }
    }
    /// Whether the face is on screen: the next launch puts it back as it was left.
    var faceShown: Bool {
        didSet { changed() }
    }

    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored lazy var driver = FaceDriver(model: model!, slot: self)
    @ObservationIgnored lazy var window = FaceWindowController(model: model!, slot: self) { [weak self] in
        self?.faceShown = false
    }

    /// The window's saved place: the first face keeps the one it had before there could be several.
    var windowName: String { id == Self.mainID ? "VisageFace" : "VisageFace-\(id)" }

    static let mainID = "main"

    private enum Key {
        static let id = "id"
        static let source = ClaudeCodeVoice.sourceKey
        static let face = ClaudeCodeVoice.faceKey
        static let realism = "realism"
        static let faceScale = "faceScale"
        static let holoColour = "holoColour"
        static let halo = "halo"
        static let scanlines = "scanlines"
        static let projector = "projector"
        static let glitches = "glitches"
        static let windowMode = "windowMode"
        static let faceShown = "faceShown"
        static let backdrop = "backdrop"
        static let bust = "bust"
    }

    /// A face from its saved settings: an entry of `faces`, or the settings Visage kept before there could
    /// be several, which use the same names. What is missing takes the first launch's value.
    init(model: AppModel, id: String, settings: [String: Any], delayMilliseconds: Int) {
        self.model = model
        self.id = id
        connection = Connection(delayMilliseconds: delayMilliseconds)
        source = settings[Key.source] as? String
        faceID = FaceLibrary.known(settings[Key.face] as? String)
        bust = settings[Key.bust] as? Bool ?? false
        // At first launch (2026-12-06): a portrait still more hologram than photograph, as large as it goes, in a
        // classic window over the blue rain, without its bust.
        realism = settings[Key.realism] as? Double ?? 0.4
        faceScale = min(max(settings[Key.faceScale] as? Double ?? 2, 0.5), 2)
        holoColour = HoloColour(rawValue: settings[Key.holoColour] as? String ?? "") ?? .braise
        halo = settings[Key.halo] as? Double ?? 1
        scanlines = settings[Key.scanlines] as? Double ?? 1
        projector = settings[Key.projector] as? Bool ?? true
        glitches = settings[Key.glitches] as? Bool ?? true
        windowMode = WindowMode(rawValue: settings[Key.windowMode] as? String ?? "") ?? .classic
        faceShown = settings[Key.faceShown] as? Bool ?? true
        // Saved as a yes or no by the first version: yes was the neon night. Never saved, the blue rain.
        switch settings[Key.backdrop] {
        case let night as Int: backdrop = Backdrop(rawValue: night) ?? .none
        case let shown as Bool: backdrop = shown ? .neonNight : .none
        default: backdrop = .blueRain
        }
    }

    /// What is saved of it, in `faces`; Claude Code's voice reads `source` and `face` there.
    var settings: [String: Any] {
        var settings: [String: Any] = [
            Key.id: id, Key.face: faceID, Key.realism: realism, Key.faceScale: faceScale,
            Key.holoColour: holoColour.rawValue, Key.halo: halo, Key.scanlines: scanlines, Key.projector: projector,
            Key.glitches: glitches, Key.windowMode: windowMode.rawValue, Key.faceShown: faceShown,
            Key.backdrop: backdrop.rawValue, Key.bust: bust,
        ]
        if let source { settings[Key.source] = source }
        return settings
    }

    static func id(of settings: [String: Any]) -> String? { settings[Key.id] as? String }

    /// Whether it shows its bust: asked for, and the face has one.
    var showsBust: Bool { bust && FaceLibrary.hasBust(faceID) }

    /// The face's name, and its AI's: how the menu and the settings tell the faces apart.
    var title: String {
        let face = FaceLibrary.choices.first { $0.id == faceID }?.name ?? "Visage"
        guard let app = connection.app else { return face }
        return "\(face) · \(app.name)"
    }

    func show() {
        window.show()
        faceShown = true
    }

    func hide() {
        window.hide()
        faceShown = false
    }

    private func changed() {
        model?.save()
    }

    /// Reads the face, or its bust, off the main thread, then fades it in over the old one, even while it speaks.
    /// The bust's director takes the stage; the preview shows its first pose, at rest. At launch (`fading`
    /// false), the face already shows the bust's first pose: the bust takes its place at once, unseen.
    func loadFace(fading: Bool = true) {
        let id = faceID
        let bust = showsBust
        Task {
            let loaded = await Task.detached { () -> (head: HeadModel, bust: Bust?) in
                if bust, let loaded = FaceLibrary.bust(id: id), let pose = loaded.poses.first { return (pose, loaded) }
                return (FaceLibrary.model(id: id), nil)
            }.value
            guard id == faceID, bust == showsBust else { return }
            driver.stage = loaded.bust.map {
                BustStage(bust: $0, seed: UInt32(truncatingIfNeeded: Int(Date().timeIntervalSince1970)), live: true)
            }
            driver.renderer?.gesture = nil
            if fading {
                driver.renderer?.fade(to: loaded.head)
                if model?.selected === self { model?.previewDriver.renderer?.fade(to: loaded.head) }
            } else {
                driver.renderer?.model = loaded.head
            }
        }
    }
}

/// The nights behind a face (spec, § 9.4), drawn by the shader: their numbers are its.
enum Backdrop: Int, CaseIterable, Identifiable {
    case none = 0
    case neonNight, amberHaze, blueRain, pinkNeon, towers, studio

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .none: String(localized: "None")
        case .neonNight: String(localized: "Neon night")
        case .amberHaze: String(localized: "Amber haze")
        case .blueRain: String(localized: "Blue rain")
        case .pinkNeon: String(localized: "Pink neon")
        case .towers: String(localized: "Towers")
        case .studio: String(localized: "Studio")
        }
    }
}
