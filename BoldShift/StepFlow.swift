import PhotosUI
import SwiftUI
import UIKit
import ImageIO

/// The moments around a step: commit → off you go, then rating → memory → success.
enum StepFlow: Identifiable {
    case start(Challenge, Variant)
    case finish(Challenge)

    var id: String {
        switch self {
        case .start(let challenge, let variant): "start-\(challenge.id)-\(variant.rawValue)"
        case .finish(let challenge): "finish-\(challenge.id)"
        }
    }
}

/// Shared frame: close button, three-part progress, the page, a pinned bottom area.
private struct FlowShell<Content: View, Footer: View>: View {
    let page: Int
    let path: Path
    let label: LocalizedStringKey
    var totalPages = 3
    var showsClose = true
    /// While typing, the footer steps aside so the keyboard never pushes it over the field.
    var hidesFooter = false
    /// The first spark's page: morning light instead of the plain ground.
    var warm = false
    let onClose: () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.beside) {
                if showsClose {
                    CloseButton(action: onClose)
                }
                SegmentBar(done: page, current: page, path: path, total: totalPages, label: label)
            }
            .padding(.horizontal, Inset.page)
            .padding(.top, Space.close)
            ScrollView {
                content
                    .padding(.horizontal, Inset.page)
                    .padding(.top, Space.peer)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !hidesFooter {
                VStack(spacing: Space.beside) { footer }
                    .padding(.horizontal, Inset.page)
                    .padding(.bottom, Space.close)
            }
        }
        .background {
            ZStack {
                Palette.ground
                LinearGradient(colors: [Palette.skyTop, Palette.goldTint], startPoint: .top, endPoint: .bottom).opacity(warm ? 1 : 0)
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(Palette.ink)
    }
}

// MARK: - Starting a step

struct StartStepFlow: View {
    let model: AppModel
    let challenge: Challenge
    let variant: Variant
    let path: Path
    var practisedLine: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var page = 0
    @State private var committed = 0
    @State private var saving = false
    @State private var startTask: Task<Void, Never>?
    @State private var expected: Nerves?

    var body: some View {
        FlowShell(page: page, path: path, label: "Starting the step", totalPages: 2,
                  showsClose: page == 0 && !saving, onClose: { dismiss() }) {
            Group {
                if page == 0 { commit } else { offYouGo }
            }
            .id(page)
            .transition(.opacity)
        } footer: {
            if page == 0 {
                if dynamicTypeSize.isAccessibilitySize {
                    Button("Start step", action: commitStart)
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .disabled(saving)
                } else {
                    SlideToCommit(title: "Slide to start", path: path, onCommit: commitStart)
                        .disabled(saving)
                }
                Button("Not now") { dismiss() }
                    .typography(.button).foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                    .disabled(saving)
            } else {
                StepCueControl(model: model, challenge: challenge)
                Button("Back to my climb") { dismiss() }.buttonStyle(PrimaryFillStyle(path: path))
            }
        }
        .interactiveDismissDisabled(saving)
        .onDisappear { startTask?.cancel() }
        .haptic(.commit, trigger: committed)
        .sound(.commit, trigger: committed)
    }

    /// The native large-text button and the normal slide share the exact
    /// same durable start boundary. Neither changes the saved variant.
    private func commitStart() {
        guard !saving else { return }
        saving = true
        startTask = Task {
            guard !Task.isCancelled else { return }
            let started = await model.begin(challenge, variant: variant, expected: expected)
            guard !Task.isCancelled else { return }
            saving = false
            guard started else { dismiss(); return }
            committed += 1
            withAnimation(Motion.crossFade) { page = 1 }
        }
    }

    private var commit: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            PipView(size: PipSize.medium, mood: .nervous)
            Text("Step \(challenge.day) · \(variant.title) version").typography(.caption)
                .foregroundStyle(Palette.goldText)
            Text(challenge.title).typography(.display).accessibilityAddTraits(.isHeader)
            Text(challenge.text(for: variant) ?? challenge.description)
                .typography(.body).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("start.exerciseInstruction")
            if let say = challenge.say { SayCard(text: say) }
            VStack(alignment: .leading, spacing: Space.beside) {
                Text("How nervous are you?").typography(.cardTitle)
                NervesScale(selection: $expected, path: path).disabled(saving)
                Text("Optional. Only for you, to compare afterwards.")
                    .typography(.caption).foregroundStyle(Palette.inkSecondary)
            }
            .padding(.vertical, Space.peer)
            Text("Only practise in a safe, appropriate setting. You can stop at any time.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var offYouGo: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            PipView(size: PipSize.large, mood: .determined)
                .frame(maxWidth: .infinity)
            Text("Off you go.").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Put your phone away and give it a try. When you're back, tap I did it, and Pip will be waiting.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if let practisedLine = practisedLine ?? challenge.say {
                card(eyebrow: "Take this with you", text: "\u{201C}\(practisedLine)\u{201D}")
            }
        }
    }

    private func card(eyebrow: LocalizedStringKey, text: String) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(eyebrow).typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
            Text(text).typography(.label).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Inset.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
    }
}

/// Read-only, optional system cue. Available both after start and for the
/// active attempt in Climb, so a user can remove it without restarting.
struct StepCueControl: View {
    let model: AppModel
    let challenge: Challenge
    /// A plain button beside another, without the note; turning it on says what shows.
    var quiet = false
    @Environment(PrivacyLock.self) private var privacy
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        if !privacy.enabled, let key = model.activityKey {
            let enabled = model.stepActivity.activeKey == key
            if quiet {
                SideButton(title: "Lock Screen", symbol: enabled ? "checkmark" : "iphone") {
                    Task {
                        await model.setStepActivity(!enabled, for: challenge)
                        guard !enabled, model.stepActivity.activeKey == key else { return }
                        toasts.show(String(localized: "On your Lock Screen: only the title and step number"))
                    }
                }
                .accessibilityLabel(enabled ? "Remove from Lock Screen" : "Keep on Lock Screen")
                .disabled(model.stepActivity.busy || model.busy)
                .task { await model.reconcileStepActivity() }
            } else {
                note(enabled)
            }
        }
    }

    private func note(_ enabled: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Button(enabled ? "Remove Lock Screen cue" : "Keep on Lock Screen") {
                Task { await model.setStepActivity(!enabled, for: challenge) }
            }
            .buttonStyle(SecondaryFillStyle())
            .disabled(model.stepActivity.busy || model.busy)
            Text("Optional: shows only this exercise’s title and step number on the Lock Screen.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task { await model.reconcileStepActivity() }
    }
}

/// Slide to commit (adapted from aaronLab/Unlocker): starting a real-world step is a deliberate
/// gesture, not a stray tap. VoiceOver and Switch Control get a plain activate action.
private struct SlideToCommit: View {
    let title: LocalizedStringKey
    let path: Path
    let onCommit: () -> Void
    // GestureState resets on system cancellation as well as on a normal lift.
    @GestureState private var translation: CGFloat? = nil
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    private let knob = Metrics.slideKnob

    var body: some View {
        GeometryReader { geometry in
            let travel = max(0, geometry.size.width - knob - Metrics.slideTrackInset * 2)
            let offset = done ? travel : min(max(0, translation ?? 0), travel)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track(for: path))
                Capsule().fill(Palette.fill(for: path).opacity(0.25))
                    .frame(width: knob + Metrics.slideTrackInset * 2 + offset)
                Text(title).typography(.button).foregroundStyle(Palette.actionDeep(for: path))
                    .frame(maxWidth: .infinity)
                    .opacity(1 - Double(offset / max(travel, 1)) * 0.8)
                Circle().fill(Palette.action(for: path))
                    .overlay {
                        Image(systemName: done ? "checkmark" : "chevron.right.2")
                            .font(.body.weight(.heavy)).foregroundStyle(Palette.onAction)
                    }
                    .frame(width: knob, height: knob)
                    .padding(Metrics.slideTrackInset)
                    .offset(x: offset)
                    .gesture(
                        DragGesture(coordinateSpace: .global)
                            .updating($translation) { value, state, transaction in
                                guard enabled, !done else { return }
                                transaction.animation = nil
                                state = value.translation.width
                            }
                            .onEnded { value in
                                // Use the actual release position, never projected momentum:
                                // an accidental flick must not start a real-world exercise.
                                guard enabled, !done, travel > 0,
                                      value.translation.width > travel * Metrics.slideCommitFraction else { return }
                                done = true
                                onCommit()
                            }
                    )
            }
            .animation(reduceMotion || translation != nil || done ? nil : Motion.snappy, value: offset)
        }
        .frame(height: knob + Metrics.slideTrackInset * 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard enabled, !done else { return }
            done = true
            onCommit()
        }
    }
}

// MARK: - Finishing a step

struct FinishStepFlow: View {
    let model: AppModel
    let challenge: Challenge
    let path: Path
    /// Steps done before this one, so the sparks count can tick up on the success screen.
    let completedBefore: Int
    /// The version they chose when starting, so the gentle version is honoured as such.
    var variant: Variant? = nil
    /// What they answered to "How nervous are you?" before starting.
    var guess: Nerves? = nil
    /// Sparks before this one: earlier steps and brave moments.
    let sparksBefore: Int
    /// The oldest note from earlier steps, echoed back when a camp is reached.
    var earlierNote: (step: Int, text: String)? = nil
    /// Camp names by number (index 0 is Camp 1).
    var campNames: [String] = []
    /// The very first step on any path: lighting the spark is the win (boards 122 and 123).
    var isFirst = false
    var onFinished: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var page = 0
    @State private var rating: DifficultyRating?
    @State private var felt: Nerves?
    @State private var daysInARow = 0
    @State private var note = ""
    @State private var pickedItem: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var showingCamera = false
    /// A picked photo still loading: Finish waits for it, so it is never silently dropped.
    private var loadingPhoto: Bool { photoRequest.isActive }
    @State private var photoFailed = false
    @State private var photoTask: Task<Void, Never>?
    @State private var photoRequest = InteractionRequest()
    @State private var finishTask: Task<Void, Never>?
    @State private var saveFailed = false
    @State private var discarding = false
    /// Something they'd have to make again if this page simply closed.
    private var hasExtras: Bool { photo != nil || loadingPhoto || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    @State private var saving = false
    @State private var sparks = 0
    @State private var burst = 0
    @State private var glow = false
    /// The count when the flow opened; the parent's value moves on once the step is saved.
    @State private var startCount: Int?
    @State private var startSparks: Int?
    @State private var startGuess: Nerves?
    /// `isFirst` when the flow opened; saving the step makes the parent's value false.
    @State private var lightsFirst = false
    @State private var lighting = false
    @State private var lit = false
    /// Short touches on the hold button: the first gets a hint, the second lights it anyway.
    @State private var shortHolds = 0
    @FocusState private var noteFocused: Bool

    var body: some View {
        ZStack {
            FlowShell(page: page, path: path, label: "Finishing the step", showsClose: page < 2 && !saving,
                      hidesFooter: noteFocused, warm: page == 2 && lightsFirst, onClose: { if hasExtras { discarding = true } else { dismiss() } }) {
                Group {
                    switch page {
                    case 0: howItWent
                    case 1: memory.disabled(saving)
                    default: if lightsFirst { firstSpark } else { success }
                    }
                }
                .id(page)
                .transition(.opacity)
            } footer: {
                switch page {
                case 0:
                    Button("Continue") { advance(to: 1) }
                        .buttonStyle(PrimaryFillStyle(path: path)).disabled(rating == nil && felt == nil)
                    Button("Skip") { rating = nil; felt = nil; advance(to: 1) }
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                case 1:
                    if saveFailed {
                        Text("This step couldn't be saved. Your progress is safe; try again.")
                            .typography(.caption).foregroundStyle(Palette.emberText)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                    if note.utf8.count > 16_384 {
                        Text("Your reflection is too long. Shorten it to finish.")
                            .typography(.caption).foregroundStyle(Palette.emberText)
                    }
                    Button(saving ? "Saving…" : loadingPhoto ? "Adding your photo…" : "Finish step") { finish() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .disabled(saving || loadingPhoto || note.utf8.count > 16_384)
                    Button("Back") { advance(to: 0) }
                        .disabled(saving)
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                default:
                    if lightsFirst && !lit {
                        holdToLight
                    } else {
                        Button("Back to my climb") { onFinished(); dismiss() }.buttonStyle(PrimaryFillStyle(path: path))
                    }
                }
            }
            if !reduceMotion && confettiPieces > 0 {
                ConfettiBurst(trigger: burst, colors: [Palette.gold, Palette.fill(for: path), Palette.pipGlow, Palette.action(for: path)],
                              pieces: confettiPieces)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .signatureHaptic(.spark, trigger: burst) { _, new in
            guard new > 0 else { return false }
            return celebration == .gentle || celebration == .bright
        }
        .signatureHaptic(.camp, trigger: burst) { _, new in
            guard new > 0, case .camp = celebration else { return false }
            return true
        }
        .sound(.spark, trigger: burst) { _, new in
            guard new > 0 else { return false }
            if case .camp = celebration { return false }
            return true
        }
        .sound(.camp, trigger: burst) { _, new in
            guard new > 0, case .camp = celebration else { return false }
            return true
        }
        .haptic(.finishSoftly, trigger: burst) { _, new in new > 0 && celebration == .steady }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            photoTask?.cancel()
            let request = photoRequest.begin()
            photoFailed = false
            photoTask = Task {
                guard !Task.isCancelled, photoRequest.accepts(request) else { return }
                let data = try? await item.loadTransferable(type: Data.self)
                guard !Task.isCancelled, photoRequest.accepts(request) else { return }
                if let data, let image = Self.preview(data) { photo = image }
                else { photoFailed = true }
                photoRequest.finish(request)
                pickedItem = nil
                photoTask = nil
            }
        }
        .onDisappear {
            cancelPhotoLoad()
            finishTask?.cancel()
        }
        .fullScreenCover(isPresented: $showingCamera) {
            CameraPicker { image in photo = image }
                .ignoresSafeArea()
        }
        .interactiveDismissDisabled(saving)
        .alert("Leave without finishing?", isPresented: $discarding) {
            Button("Leave", role: .destructive) { dismiss() }
            Button("Stay", role: .cancel) {}
        } message: { Text("Your note and photo haven't been saved.") }
        .onAppear {
            guard startCount == nil else { return }
            startCount = completedBefore
            startSparks = sparksBefore
            startGuess = guess
            lightsFirst = isFirst
        }
    }

    /// The moment matches how the step felt, not one canned animation.
    private enum Celebration: Equatable {
        /// Every seventh step: the big burst and a line from their own journal.
        case camp(Int)
        /// Rated too hard: a warm glow, no confetti.
        case steady
        /// The gentle version: a small burst and full credit.
        case gentle
        case bright
    }

    private var celebration: Celebration {
        let count = (startCount ?? completedBefore) + 1
        if count % 7 == 0 && count <= 56 { return .camp(count / 7) }
        if rating == .hard || (rating == nil && felt == .very) { return .steady }
        if variant == .gentle { return .gentle }
        return .bright
    }

    private var confettiPieces: Int {
        switch celebration {
        case .camp: Motion.campConfettiCount
        case .bright, .gentle, .steady: 0
        }
    }

    private func advance(to next: Int) {
        noteFocused = false
        withAnimation(Motion.crossFade) { page = next }
    }

    private func finish() {
        guard !saving else { return }
        saving = true
        saveFailed = false
        noteFocused = false
        finishTask = Task {
            guard !Task.isCancelled else { return }
            let data = photo.flatMap(Self.jpeg)
            // Keep optional input available for retry if encoding or saving fails.
            guard (photo == nil || data != nil),
                  await model.complete(challenge, rating: rating, felt: felt, note: note, photo: data) else {
                guard !Task.isCancelled else { return }
                saving = false
                saveFailed = true
                return
            }
            guard !Task.isCancelled else { return }
            let before = startSparks ?? sparksBefore
            sparks = before
            if case .ready(let profile) = model.launch { daysInARow = model.daysInARow(for: profile) }
            advance(to: 2)
            // The first time, nothing plays until they light it themselves.
            guard !lightsFirst else { return }
            do { try await Task.sleep(for: .seconds(0.35)) } catch { return }
            guard !Task.isCancelled else { return }
            // Only now: changing the button back while it fades out made it flash purple.
            saving = false
            burst += 1
            withAnimation(Motion.change(reduceMotion)) { sparks = before + 1 }
            if celebration == .steady && !reduceMotion {
                withAnimation(Motion.glide) { glow = true }
            }
        }
    }

    private func cancelPhotoLoad() {
        photoRequest.cancel()
        photoTask?.cancel()
        photoTask = nil
        pickedItem = nil
    }

    /// Downsample picked HEIC/JPEG/PNG without inflating a full-resolution frame.
    /// Reject very large/invalid inputs and leave the optional memory empty for retry.
    static func preview(_ data: Data) -> UIImage? {
        guard data.count <= 64 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...16000).contains(width), (1...16000).contains(height), width * height <= 100_000_000,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1600,
                  kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Pixel-bounded JPEG. The cap keeps a full 180-memory backup portable.
    static func jpeg(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest.isFinite, longest > 0 else { return nil }
        for target in [CGFloat(1600), 1200, 900, 640, 320] {
            let scale = min(1, target / longest)
            let size = CGSize(width: max(1, (image.size.width * scale).rounded(.down)), height: max(1, (image.size.height * scale).rounded(.down)))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            for quality in [CGFloat(0.75), 0.55, 0.35] {
                if let data = resized.jpegData(compressionQuality: quality),
                   data.count <= ProgressStore.maximumNewPhotoBytes { return data }
            }
        }
        return nil
    }

    private var howItWent: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.close) {
                Text("Step \(challenge.day) · \(challenge.title)").typography(.caption).textCase(.uppercase)
                    .tracking(0.5).foregroundStyle(Palette.goldText)
                Text("How was it, really?").typography(.display).accessibilityAddTraits(.isHeader)
                Text("Both are optional. They help Pip suggest the right version next time.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Space.beside) {
                Text("How nervous were you?").typography(.cardTitle)
                NervesScale(selection: $felt, guess: startGuess, path: path)
            }
            VStack(alignment: .leading, spacing: Space.beside) {
                Text("And the step itself?").typography(.cardTitle)
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: Space.close)) : AnyLayout(HStackLayout(spacing: Space.close))
                layout {
                    ratingOption(.easy, "Too easy")
                    ratingOption(.right, "Just right")
                    ratingOption(.hard, "Too hard")
                }
                .haptic(.choose, trigger: rating)
                .sound(.choose, trigger: rating) { _, new in new != nil }
            }
        }
        .padding(.top, Space.beside)
    }

    private func ratingOption(_ value: DifficultyRating, _ title: LocalizedStringKey) -> some View {
        Button {
            withAnimation(Motion.choose(reduceMotion)) { rating = rating == value ? nil : value }
        } label: {
            Text(title).typography(.label)
                .foregroundStyle(rating == value ? Palette.action(for: path) : Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: Metrics.primaryHeight)
                .choiceSurface(rating == value, path: path)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(rating == value ? .isSelected : [])
    }

    private func comparisonTitle(_ guess: Nerves, _ felt: Nerves) -> LocalizedStringKey {
        felt < guess ? "Better than you guessed" : felt > guess ? "Harder than you guessed, and you did it" : "Just as you guessed, and you did it"
    }

    private var memory: some View {
        VStack(alignment: .leading, spacing: Space.beside) {
            Text("Keep a memory").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Optional. A photo of where it happened, or a line about how it felt. Saved on this iPhone.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if loadingPhoto {
                ProgressView()
                    .frame(maxWidth: .infinity).frame(height: 220)
                    .background(Palette.cardMuted, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    .accessibilityLabel("Adding your photo")
                Button("Cancel photo") { cancelPhotoLoad() }
                    .buttonStyle(SecondaryFillStyle())
            } else if let photo {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                        .accessibilityLabel("Your photo")
                    CloseButton(label: "Remove photo", overPhoto: true) {
                        self.photo = nil
                        cancelPhotoLoad()
                    }
                }
            } else {
                HStack(spacing: Space.beside) {
                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        Label("Choose photo", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(SecondaryFillStyle())
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showingCamera = true } label: { Label("Take photo", systemImage: "camera") }
                            .buttonStyle(SecondaryFillStyle())
                    }
                }
            }
            if photoFailed {
                Text("That photo couldn't be added. It may still be downloading from iCloud; try again or choose another.")
                    .typography(.caption).foregroundStyle(Palette.emberText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: Space.close) {
                Text("A note · Optional").typography(.label)
                TextField("What happened? How did it feel?", text: $note, axis: .vertical)
                    .typography(.body)
                    .lineLimit(3...6)
                    .focused($noteFocused)
                    .accessibilityIdentifier("finish.note")
                    .submitLabel(.done)
                    // Return finishes the note (a line, not an essay) and brings the buttons back.
                    .onChange(of: note) { _, new in
                        if new.hasSuffix("\n") { note = String(new.dropLast()); noteFocused = false }
                    }
                    .padding(Inset.row)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline))
            }
        }
    }

    /// One page: hold, Pip lights up, and that is the celebration.
    private var firstSpark: some View {
        VStack(spacing: Space.beside) {
            Text("Step 1, done").typography(.caption).textCase(.uppercase).tracking(0.5)
                .foregroundStyle(Palette.goldText)
            Text(lit ? "Your first spark is lit" : "Light your first spark")
                .typography(.display).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ZStack {
                Circle().fill(Palette.card.opacity(0.45))
                Circle().stroke(Palette.pipLight, lineWidth: Self.ringWidth) // design-lint: ignore -- the burning ring is artwork, not an outline
                Circle().trim(from: 0, to: lit || lighting ? 1 : 0)
                    .stroke(Palette.gold, style: StrokeStyle(lineWidth: Self.ringWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                // Behind Pip, over the ring and well past it.
                SparkBurst(trigger: burst, size: Self.ringSize, delay: 0.02, reach: 2.2)
                PipView(size: PipSize.large, mood: lit ? .celebrating : .happy)
                    .scaleEffect(lit && !reduceMotion ? 1.1 : 1)
            }
            .frame(width: Self.ringSize, height: Self.ringSize)
            .padding(.vertical, Space.section)
            if lit {
                sparksChip
                if celebration == .steady {
                    Text(successLine)
                        .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                comparison
            } else {
                Text(shortHolds > 0 ? "Keep your finger on the button a little longer." : "Every brave step lights one.")
                    .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .haptic(.commit, trigger: lighting) { _, new in new }
    }
    private static let ringSize: CGFloat = 236
    private static let ringWidth: CGFloat = 7

    private var holdToLight: some View {
        Text("Hold to light it")
            .modifier(PrimaryFill(path: path, pressed: lighting))
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: Motion.lightDuration, maximumDistance: 80) {
                light()
            } onPressingChanged: { pressing in
                guard !lit else { return }
                withAnimation(pressing ? Motion.light : Motion.release) { lighting = pressing }
                guard !pressing else { return }
                // Nobody gets stuck here: a second short touch counts.
                if shortHolds > 0 { light() } else { withAnimation(Motion.change(reduceMotion)) { shortHolds = 1 } }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { light() }
    }

    private func light() {
        guard !lit else { return }
        withAnimation(Motion.finish(reduceMotion)) { lit = true; lighting = false }
        saving = false
        burst += 1
        withAnimation(Motion.change(reduceMotion)) { sparks = (startSparks ?? sparksBefore) + 1 }
        AccessibilityNotification.Announcement(String(localized: "Your first spark is lit")).post()
    }

    private var sparksChip: some View {
        HStack(spacing: Space.close) {
            SparkleShape().fill(Palette.gold).frame(width: 16, height: 16).accessibilityHidden(true)
            Text(sparks == 1 ? "1 spark" : "\(sparks) sparks").typography(.label).foregroundStyle(Palette.goldText)
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(sparks)))
        }
        .padding(.horizontal, Inset.chip).padding(.vertical, Space.close)
        .background(lightsFirst ? Palette.card : Palette.goldTint, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var comparison: some View {
        if let guess = startGuess, let felt {
            VStack(alignment: .leading, spacing: Space.beside) {
                Eyebrow(comparisonTitle(guess, felt))
                NervesComparison(guess: guess, felt: felt, path: path)
            }
            .padding(Inset.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
            .padding(.top, Space.beside)
        }
    }

    private var success: some View {
        VStack(spacing: Space.beside) {
            PipView(size: PipSize.hero, mood: celebration == .steady ? .relieved : .celebrating)
                .background {
                    if celebration == .bright || celebration == .gentle {
                        // Past Pip's edges, or Pip would hide them.
                        SparkBurst(trigger: burst, size: PipSize.hero, reach: 1.6)
                    }
                    // Too hard: no confetti, a slow warm glow instead.
                    Circle().fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.55), Palette.pipGlow.opacity(0)],
                                                 center: .center, startRadius: 10, endRadius: 170))
                        .frame(width: 340, height: 340)
                        .scaleEffect(glow ? 1 : 0.6)
                        .opacity(celebration == .steady ? (glow || reduceMotion ? 1 : 0) : 0)
                        .accessibilityHidden(true)
                }
                .padding(.top, Space.peer)
            if case .camp(let number) = celebration {
                Text("Camp \(number) reached").typography(.caption).textCase(.uppercase).tracking(0.5)
                    .foregroundStyle(Palette.goldText)
                Text(campNames.indices.contains(number - 1) && !campNames[number - 1].isEmpty
                     ? campNames[number - 1] : "Step \(challenge.day), done.")
                    .typography(.display).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            } else {
                Text("Step \(challenge.day), done.").typography(.display).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(successLine)
                .typography(.body).foregroundStyle(Palette.inkSecondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            sparksChip
            if let days = daysInARowText(daysInARow) {
                Text(days).typography(.caption).foregroundStyle(Palette.inkSecondary)
                    .accessibilityIdentifier("success.days")
            }
            comparison
            if case .camp = celebration, let earlierNote {
                // Proof of growth in their own words.
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("Back on Step \(earlierNote.step), you wrote:").typography(.caption).foregroundStyle(Palette.inkSecondary)
                    Text("“\(earlierNote.text)”").typography(.label).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Look how far you've come.").typography(.caption).foregroundStyle(Palette.goldText)
                }
                .padding(Inset.row)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
                .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.hairline, lineWidth: Stroke.hairline))
                .accessibilityElement(children: .combine)
                .padding(.top, Space.close)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var successLine: LocalizedStringKey {
        if challenge.day == 60 { return "You reached the end of this climb. Every step counts." }
        return switch celebration {
        case .camp: "Seven steps of courage, and Pip is brighter for every one."
        case .steady: "That took real nerve. Pip will offer a gentler version next time, and that's fine."
        case .gentle: "The gentle version counts in full. You showed up, and Pip is a little brighter."
        case .bright: "That took courage. Pip is a little brighter, and your next step opens tomorrow."
        }
    }
}

/// The camera, for a photo of the moment (the camera-picker idea; Apple's PhotosPicker covers the library).
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

// MARK: - Confetti

/// A one-shot confetti burst for finishing a step (the ShipSwift Canvas + TimelineView pattern):
/// paper pieces fall with drag and flip, in brand colours, and the clock stops when it's over.
/// Callers skip it under Reduce Motion.
struct ConfettiBurst: View {
    let trigger: Int
    let colors: [Color]
    @State private var start: Date?
    var pieces = Motion.campConfettiCount
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let duration = Motion.campBurstDuration

    var body: some View {
        TimelineView(.animation(minimumInterval: Motion.celebrationFrameInterval, paused: start == nil)) { context in
            Canvas { canvas, size in
                guard let start, !colors.isEmpty, pieces > 0 else { return }
                let t = context.date.timeIntervalSince(start)
                guard t >= 0, t < duration else { return }
                for index in 0..<pieces { drawPiece(index, time: t, canvas: canvas, size: size) }
            }
        }
        .onChange(of: trigger) { _, new in
            if new > 0 && scenePhase == .active && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled { start = .now }
        }
        .task(id: start) {
            guard start != nil else { return }
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled else { return }
            start = nil
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { start = nil } }
        .onChange(of: reduceMotion) { _, on in if on { start = nil } }
        .onDisappear { start = nil }
        .accessibilityHidden(true)
    }

    private func drawPiece(_ index: Int, time t: Double, canvas: GraphicsContext, size: CGSize) {
        func random(_ salt: Double) -> Double {
            let x = sin(Double(index) * 12.9898 + salt * 78.233) * 43_758.5453
            return x - x.rounded(.down)
        }
        let width = Double(size.width), height = Double(size.height)
        let left = index % 2 == 0
        let startX = width * (left ? 0.05 : 0.95)
        let speedX = width * (0.08 + 0.6 * random(2)) * (left ? 1 : -1)
        let speedY = -height * (0.5 + 0.9 * random(3))
        let drag = 1.9
        let decay = (1 - exp(-drag * t)) / drag
        let sway = sin(t * (2 + 2 * random(10)) + random(11) * 6) * 14
        let x = startX + speedX * decay + sway
        let fall = height * (0.12 + 0.06 * random(12)) * t
        let gravity = 0.5 * height * 0.05 * t * t
        let y = height * 0.72 + speedY * decay + fall + gravity
        let flip = cos(t * (4 + 6 * random(4)) + random(5) * .pi)
        let spin = Angle.radians(t * (2 + 4 * random(6)) * (random(7) > 0.5 ? 1 : -1))
        let fade = t > duration - 0.6 ? (duration - t) / 0.6 : 1
        var piece = canvas
        piece.opacity = fade
        piece.translateBy(x: CGFloat(x), y: CGFloat(y))
        piece.rotate(by: spin)
        piece.scaleBy(x: 1, y: CGFloat(max(0.15, abs(flip))))
        let color = colors[Int(random(13) * Double(colors.count)) % colors.count]
        let w = CGFloat(8 + 6 * random(8)), h = CGFloat(12 + 8 * random(9))
        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        switch index % 3 {
        case 0: piece.fill(SwiftUI.Path(rect), with: .color(color))
        case 1: piece.fill(SwiftUI.Path(ellipseIn: CGRect(x: -w / 2, y: -w / 2, width: w, height: w)), with: .color(color))
        default: piece.fill(SparkleShape().path(in: CGRect(x: -h / 2, y: -h / 2, width: h, height: h)), with: .color(color))
        }
    }

}
