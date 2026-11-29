import SwiftUI

/// The settings (spec, § 9.2), in the charter's colours: the mark alive, the connection; the face as they
/// make it, at rest, on the left; the face, the window and the sync, each in its card, on the right.
struct SettingsView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 16) {
                AnimatedMark(size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Settings").font(.title.weight(.semibold))
                    Text(connection).foregroundStyle(Palette.cendreClaire)
                }
                Spacer()
                Button("Connect my AI…") { model.showConnectWindow() }
            }
            .padding(.top, 28)
            .padding(.horizontal, 24)

            FaceTabs(model: model)
                .padding(.horizontal, 24)

            HStack(alignment: .top, spacing: 20) {
                FacePreview(model: model)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        BrandCard(title: String(localized: "Face")) {
                            FaceGrid(model: model)
                            BustToggle(model: model)
                            RealismSlider(model: model)
                            FaceSizeSlider(model: model)
                        }
                        BrandCard(title: String(localized: "Hologram")) {
                            HologramSettings(model: model)
                        }
                        BrandCard(title: String(localized: "Conversation")) {
                            ConversationSettings(model: model)
                        }
                        BrandCard(title: String(localized: "Camera")) {
                            CameraSettings(model: model)
                        }
                        BrandCard(title: String(localized: "Window")) {
                            WindowModeChoice(model: model)
                        }
                        BrandCard(title: String(localized: "Sync")) {
                            SyncSettings(model: model)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .padding(.horizontal, 24)
        }
        .frame(width: 860, height: 720)
        .background(Color(nsColor: Palette.charbon))
        .foregroundStyle(Palette.orPale)
        .tint(Palette.braise)
    }

    private var connection: String {
        guard let app = model.connection.app else { return String(localized: "Not connected") }
        return model.connection.state == .connected
            ? String(localized: "Connected to \(app.name)") : String(localized: "Waiting for \(app.name)")
    }
}

/// The faces, one tab each, to set them one by one; and a face to add, or the selected one to remove
/// (spec, § 9.3). The cards below show the selected face, but for the shared ones: the camera, the sync.
struct FaceTabs: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            if model.slots.count > 1 {
                Picker("Face", selection: Binding(get: { model.selectedID }, set: { model.selectedID = $0 })) {
                    ForEach(model.slots) { Text($0.title).tag($0.id) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Button("Add a face") { model.addFace() }
            if model.slots.count > 1 {
                Button("Remove this face") { model.removeFace(model.selected) }
            }
            Spacer()
        }
    }
}

/// The sync: how long the voice waits, how early the lips move, and the offset for Bluetooth headphones.
struct SyncSettings: View {
    let model: AppModel

    var body: some View {
        MillisecondsSlider(
            title: String(localized: "Delay"), value: model.delayMilliseconds, range: 80...300,
            help: String(
                localized: "How long the voice waits for the face to read ahead. Unnoticeable in a conversation.")
        ) { model.delayMilliseconds = $0 }
        MillisecondsSlider(
            title: String(localized: "Anticipation"), value: model.anticipationMilliseconds, range: 0...120,
            help: String(localized: "How early the lips move before the sound, as in a real face.")
        ) { model.anticipationMilliseconds = $0 }
        MillisecondsSlider(
            title: String(localized: "Lip offset"), value: model.extraLatencyMilliseconds, range: -100...300,
            help: String(localized: "For Bluetooth headphones, which play the sound later than the speakers.")
        ) { model.extraLatencyMilliseconds = $0 }
    }
}

private struct MillisecondsSlider: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let help: String
    let set: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value) ms").monospacedDigit().foregroundStyle(Palette.cendreClaire)
            }
            Slider(
                value: Binding(get: { Double(value) }, set: { set(Int($0)) }),
                in: Double(range.lowerBound)...Double(range.upperBound), step: 10)
            Text(help).font(.caption).foregroundStyle(Palette.cendreClaire)
        }
    }
}

/// From the hologram of points to the face as real as its model allows (spec, § 8.3).
struct RealismSlider: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Realism")
                Spacer()
                Text(model.realism, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    .foregroundStyle(Palette.cendreClaire)
            }
            Slider(value: Binding(get: { model.realism }, set: { model.realism = $0 }), in: 0...1) {
                EmptyView()
            } minimumValueLabel: {
                Text("Hologram")
            } maximumValueLabel: {
                Text("Real")
            }
            Text("From the hologram's light to the photograph: the hologram fades as the face becomes real.")
                .font(.caption).foregroundStyle(Palette.cendreClaire)
        }
    }
}

/// The face with its upper body, for a face that has a bust (spec, § 8.4).
struct BustToggle: View {
    let model: AppModel

    var body: some View {
        if FaceLibrary.hasBust(model.faceID) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Bust", isOn: Binding(get: { model.bust }, set: { model.bust = $0 }))
                Text(
                    "The face with its upper body: another pose for each sentence, a gesture now and then in the silences."
                )
                .font(.caption).foregroundStyle(Palette.cendreClaire)
            }
        }
    }
}

/// The face's size, from half to twice its default window.
struct FaceSizeSlider: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Face size")
                Spacer()
                Text(model.faceScale, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    .foregroundStyle(Palette.cendreClaire)
            }
            // Rounded to 5 % here rather than by the slider's step, which draws thirty ticks under it.
            Slider(
                value: Binding(get: { model.faceScale }, set: { model.faceScale = ($0 * 20).rounded() / 20 }),
                in: 0.5...2
            ) {
                EmptyView()
            } minimumValueLabel: {
                Image(systemName: "person.crop.circle").imageScale(.small)
            } maximumValueLabel: {
                Image(systemName: "person.crop.circle").imageScale(.large)
            }
        }
    }
}
