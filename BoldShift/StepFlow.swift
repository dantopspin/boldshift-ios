import PhotosUI
import SwiftUI
import UIKit

/// The two moments around a real-world step, two or three short screens in one full-screen flow:
/// starting (commit → off you go) and finishing (how did it go → keep a memory → success).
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
    var total = 3
    var showsClose = true
    /// While typing, the footer steps aside so the keyboard never pushes it over the field.
    var hidesFooter = false
    let onClose: () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Metrics.medium) {
                if showsClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.footnote.weight(.heavy)).foregroundStyle(Palette.inkSecondary)
                            .frame(width: 38, height: 38)
                            .background(Palette.card, in: Circle())
                            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                    }
                    .accessibilityLabel("Close")
                }
                SegmentBar(done: page, current: page, path: path, total: total, label: label)
            }
            .padding(.horizontal, Metrics.pageInset)
            .padding(.top, Metrics.small)
            ScrollView {
                content
                    .padding(.horizontal, Metrics.pageInset)
                    .padding(.top, Metrics.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if !hidesFooter {
                VStack(spacing: Metrics.small) { footer }
                    .padding(.horizontal, Metrics.pageInset)
                    .padding(.bottom, Metrics.small)
            }
        }
        .background(Palette.ground.ignoresSafeArea())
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 1
    @State private var starting = false
    @State private var committed = 0

    var body: some View {
        FlowShell(page: page - 1, path: path, label: "Starting the step", total: 2, showsClose: page < 2 && !starting, onClose: { dismiss() }) {
            Group {
                switch page {
                case 1: commit
                default: offYouGo
                }
            }
            .id(page)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
        } footer: {
            switch page {
            case 1:
                SlideToCommit(title: "Slide to start", path: path) {
                    guard !starting else { return }
                    starting = true
                    Task {
                        let saved = await model.begin(challenge, variant: variant)
                        starting = false
                        guard saved else { dismiss(); return }
                        committed += 1
                        advance(to: 2)
                    }
                }
                Button("Not now") { dismiss() }
                    .disabled(starting)
                    .typography(.button).foregroundStyle(Palette.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            default:
                Button("Back to my climb") { dismiss() }.buttonStyle(PrimaryFillStyle(path: path))
            }
        }
        .interactiveDismissDisabled(starting)
        .haptic(.impact(weight: .medium), trigger: committed)
        .sound(.commit, trigger: committed)
    }

    private func advance(to next: Int) {
        withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) { page = next }
    }

    private var commit: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            PipView(size: 120, mood: .curious)
                .frame(maxWidth: .infinity)
            Text("Make it yours.").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Step \(challenge.day) · \(variant.title)").typography(.caption).foregroundStyle(Palette.inkSecondary)
            Text(challenge.title).typography(.cardTitle)
            if let practisedLine {
                card(eyebrow: "The line you practised", text: practisedLine)
            }
            Text("When you start, the step is yours to try, at your pace. You can switch to the gentle version or stop at any time, and it still counts as courage.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            Text("Only practise in a safe, appropriate setting.")
                .typography(.caption).foregroundStyle(Palette.inkSecondary)
        }
    }

    private var offYouGo: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            PipView(size: 140, mood: .celebrating)
                .frame(maxWidth: .infinity)
            Text("Off you go.").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Put your phone away and give it a try. When you're back, tap I did it, and Pip will be waiting.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if let practisedLine {
                card(eyebrow: "Take this with you", text: "\u{201C}\(practisedLine)\u{201D}")
            }
        }
    }

    private func card(eyebrow: LocalizedStringKey, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(eyebrow).typography(.caption).textCase(.uppercase).tracking(0.5).foregroundStyle(Palette.goldText)
            Text(text).typography(.label).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Metrics.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Metrics.chipCardRadius))
        .accessibilityElement(children: .combine)
    }
}

/// Slide to commit (adapted from aaronLab/Unlocker): starting a real-world step is a deliberate
/// gesture, not a stray tap. VoiceOver and Switch Control get a plain activate action.
private struct SlideToCommit: View {
    let title: LocalizedStringKey
    let path: Path
    let onCommit: () -> Void
    @State private var offset: CGFloat = 0
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let knob: CGFloat = 56

    var body: some View {
        GeometryReader { geometry in
            let travel = max(0, geometry.size.width - knob - 8)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.tint(for: path))
                Capsule().fill(Palette.fill(for: path).opacity(0.25))
                    .frame(width: knob + 8 + offset)
                Text(title).typography(.button).foregroundStyle(Palette.action(for: path))
                    .frame(maxWidth: .infinity)
                    .opacity(1 - Double(offset / max(travel, 1)) * 0.8)
                Circle().fill(Palette.action(for: path))
                    .overlay {
                        Image(systemName: done ? "checkmark" : "chevron.right.2")
                            .font(.body.weight(.heavy)).foregroundStyle(Palette.onAction)
                    }
                    .frame(width: knob, height: knob)
                    .padding(4)
                    .offset(x: offset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                guard !done else { return }
                                offset = min(max(0, value.translation.width), travel)
                            }
                            .onEnded { _ in
                                guard !done else { return }
                                if offset > travel * 0.85 {
                                    offset = travel
                                    done = true
                                    onCommit()
                                } else {
                                    withAnimation(reduceMotion ? nil : Motion.snappy) { offset = 0 }
                                }
                            }
                    )
            }
        }
        .frame(height: knob + 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard !done else { return }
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
    /// The oldest note from earlier steps, echoed back when a camp is reached.
    var earlierNote: (step: Int, text: String)? = nil
    /// Camp names by number (index 0 is Camp 1).
    var campNames: [String] = []
    var onFinished: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var rating: DifficultyRating?
    @State private var note = ""
    @State private var pickedItem: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var showingCamera = false
    /// A picked photo still loading: Finish waits for it, so it is never silently dropped.
    @State private var loadingPhoto = false
    @State private var photoFailed = false
    @State private var saveFailed = false
    @State private var saving = false
    @State private var sparks = 0
    @State private var burst = 0
    @State private var glow = false
    /// The count when the flow opened; the parent's value moves on once the step is saved.
    @State private var startCount: Int?
    @FocusState private var noteFocused: Bool

    var body: some View {
        ZStack {
            FlowShell(page: page, path: path, label: "Finishing the step", showsClose: page < 2 && !saving,
                      hidesFooter: noteFocused, onClose: { dismiss() }) {
                Group {
                    switch page {
                    case 0: howItWent
                    case 1: memory
                    default: success
                    }
                }
                .id(page)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            } footer: {
                switch page {
                case 0:
                    Button("Continue") { advance(to: 1) }.buttonStyle(PrimaryFillStyle(path: path)).disabled(rating == nil)
                    Button("Skip") { advance(to: 1) }
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                case 1:
                    if saveFailed {
                        Text("This step and memory couldn’t be saved. Shorten the note or remove the photo and try again.")
                            .typography(.caption).foregroundStyle(Palette.emberText)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                    Button(saving ? "Saving…" : loadingPhoto ? "Adding your photo…" : "Finish step") { finish() }
                        .buttonStyle(PrimaryFillStyle(path: path))
                        .disabled(saving || loadingPhoto || note.utf8.count > 16_384)
                    Button("Back") { advance(to: 0) }
                        .disabled(saving || loadingPhoto)
                        .typography(.button).foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                default:
                    Button("Back to my climb") { onFinished() }.buttonStyle(PrimaryFillStyle(path: path))
                }
            }
            if !reduceMotion && confettiPieces > 0 {
                ConfettiBurst(trigger: burst, colors: [Palette.gold, Palette.fill(for: path), Palette.pipGlow, Palette.action(for: path)],
                              pieces: confettiPieces)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .haptic(.success, trigger: burst) { _, new in new > 0 && celebration != .steady }
        .sound(.spark, trigger: burst) { _, new in
            guard new > 0 else { return false }
            if case .camp = celebration { return false }
            return true
        }
        .sound(.camp, trigger: burst) { _, new in
            guard new > 0, case .camp = celebration else { return false }
            return true
        }
        .haptic(.impact(flexibility: .soft, intensity: 0.7), trigger: burst) { _, new in new > 0 && celebration == .steady }
        .task(id: pickedItem) {
            guard let item = pickedItem else { return }
            loadingPhoto = true
            photoFailed = false
            let data = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled, pickedItem == item else { return }
            if let data, let image = UIImage(data: data) { photo = image }
            else { photoFailed = true }
            loadingPhoto = false
            pickedItem = nil
        }
        .fullScreenCover(isPresented: $showingCamera) {
            CameraPicker { image in photo = image }
                .ignoresSafeArea()
        }
        .interactiveDismissDisabled(saving || page == 2)
        .onAppear { if startCount == nil { startCount = completedBefore } }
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
        if rating == .hard { return .steady }
        if variant == .gentle { return .gentle }
        return .bright
    }

    private var confettiPieces: Int {
        switch celebration {
        case .camp: 220
        case .bright: 140
        case .gentle: 50
        case .steady: 0
        }
    }

    private func advance(to next: Int) {
        noteFocused = false
        withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) { page = next }
    }

    private func finish() {
        guard !saving else { return }
        saving = true
        saveFailed = false
        noteFocused = false
        Task {
            // A failed save never shows "done": the photo and note stay here to try again.
            let data = photo.flatMap(Self.jpeg)
            guard photo == nil || data != nil,
                  await model.finishStep(challenge, rating: rating, note: note, jpeg: data) else {
                saving = false
                saveFailed = true
                return
            }
            saving = false
            let before = startCount ?? completedBefore
            sparks = before
            advance(to: 2)
            do { try await Task.sleep(for: .seconds(0.35)) } catch { return }
            burst += 1
            withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) { sparks = before + 1 }
            if celebration == .steady && !reduceMotion {
                withAnimation(Motion.glide) { glow = true }
            }
        }
    }

    /// At most 1600 pixels, no original photo metadata. Reduce quality if needed.
    static func jpeg(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, 1600 / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        for quality in [0.75, 0.55, 0.35] {
            if let data = resized.jpegData(compressionQuality: quality), data.count <= ProgressStore.maximumPhotoBytes { return data }
        }
        return nil
    }

    private var howItWent: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            PipView(size: 92, mood: .listening)
            Text("Step \(challenge.day) · \(challenge.title)").typography(.caption).textCase(.uppercase)
                .tracking(0.5).foregroundStyle(Palette.goldText)
            Text("How did it go?").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Optional. It helps Pip suggest the right version next time.")
                .typography(.body).foregroundStyle(Palette.inkSecondary)
            VStack(spacing: Metrics.small) {
                ratingOption(.easy, "Too easy", "Ready for a little more")
                ratingOption(.right, "Just right", "A good stretch")
                ratingOption(.hard, "Too hard", "Gentler next time, and that's fine")
            }
            .padding(.top, Metrics.tight)
        }
    }

    private func ratingOption(_ value: DifficultyRating, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.snappy) { rating = rating == value ? nil : value }
        } label: {
            HStack(spacing: Metrics.medium) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).typography(.label).foregroundStyle(Palette.ink)
                    Text(detail).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: rating == value ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(rating == value ? Palette.action(for: path) : Palette.disabledMark)
                    .accessibilityHidden(true)
            }
            .padding(Metrics.medium)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            .background(rating == value ? Palette.tint(for: path) : Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
            .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius)
                .strokeBorder(rating == value ? Palette.fill(for: path) : Palette.hairline, lineWidth: rating == value ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(rating == value ? .isSelected : [])
        .haptic(.selection, trigger: rating)
        .sound(.choose, trigger: rating) { _, new in new == value }
    }

    private var memory: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            Text("Keep a memory").typography(.display).accessibilityAddTraits(.isHeader)
            Text("Optional. A photo of where it happened, or a line about how it felt. Saved only on this iPhone.")
                .typography(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if loadingPhoto {
                ProgressView()
                    .frame(maxWidth: .infinity).frame(height: 220)
                    .background(Palette.cardMuted, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                    .accessibilityLabel("Adding your photo")
            } else if let photo {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
                        .accessibilityLabel("Your photo")
                    Button {
                        self.photo = nil
                        pickedItem = nil
                    } label: {
                        Image(systemName: "xmark").font(.footnote.weight(.heavy)).foregroundStyle(Palette.onAction)
                            .frame(width: 34, height: 34).background(Palette.ink.opacity(0.6), in: Circle())
                            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                    }
                    .accessibilityLabel("Remove photo")
                }
            } else {
                HStack(spacing: Metrics.small) {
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
            VStack(alignment: .leading, spacing: Metrics.tight) {
                Text("A note · Optional").typography(.label)
                TextField("What happened? How did it feel?", text: $note, axis: .vertical)
                    .typography(.body)
                    .lineLimit(3...6)
                    .focused($noteFocused)
                    .submitLabel(.done)
                    // Return finishes the note (a line, not an essay) and brings the buttons back.
                    .onChange(of: note) { _, new in
                        if new.hasSuffix("\n") { note = String(new.dropLast()); noteFocused = false }
                    }
                    .padding(Metrics.medium)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.optionRadius))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.optionRadius).strokeBorder(Palette.hairline, lineWidth: 1))
            }
        }
    }

    private var success: some View {
        VStack(spacing: Metrics.medium) {
            PipView(size: 190, mood: celebration == .steady ? .encouraging : .celebrating)
                .background {
                    // Too hard: no confetti, a slow warm glow instead.
                    Circle().fill(RadialGradient(colors: [Palette.pipGlow.opacity(0.55), Palette.pipGlow.opacity(0)],
                                                 center: .center, startRadius: 10, endRadius: 170))
                        .frame(width: 340, height: 340)
                        .scaleEffect(glow ? 1 : 0.6)
                        .opacity(celebration == .steady ? (glow || reduceMotion ? 1 : 0) : 0)
                        .accessibilityHidden(true)
                }
                .padding(.top, Metrics.large)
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
            HStack(spacing: 6) {
                SparkleShape().fill(Palette.gold).frame(width: 16, height: 16).accessibilityHidden(true)
                Text("\(sparks) sparks").typography(.label).foregroundStyle(Palette.goldText)
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(sparks)))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Palette.goldTint, in: Capsule())
            .accessibilityElement(children: .combine)
            if challenge.day < 60, let next = model.curriculum?.challenge(path: path, day: challenge.day + 1) {
                VStack(alignment: .leading, spacing: Metrics.tight) {
                    Eyebrow("Tomorrow")
                    Text(next.title).typography(.cardTitle)
                    Text("Your next step opens on the next day.").typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .padding(Metrics.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            }
            if case .camp = celebration, let earlierNote {
                // Proof of growth in their own words.
                VStack(alignment: .leading, spacing: Metrics.tight) {
                    Text("Back on Step \(earlierNote.step), you wrote:").typography(.caption).foregroundStyle(Palette.inkSecondary)
                    Text("“\(earlierNote.text)”").typography(.label).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Look how far you've come.").typography(.caption).foregroundStyle(Palette.goldText)
                }
                .padding(Metrics.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius).strokeBorder(Palette.hairline, lineWidth: 1))
                .accessibilityElement(children: .combine)
                .padding(.top, Metrics.small)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var successLine: LocalizedStringKey {
        if challenge.day == 60 { return "You reached the summit. Take a moment to notice what you practised." }
        return switch celebration {
        case .camp: "Seven steps of courage. Pip is brighter, and the next stretch opens tomorrow."
        case .steady: "That took real nerve. Pip will offer a gentler version next time, and that's fine."
        case .gentle: "The gentle version counts in full. You showed up, and Pip is a little brighter."
        case .bright: "That took courage. Pip is a little brighter, and your next step opens tomorrow."
        }
    }
}

/// The camera, for a photo of the moment (the camera-picker idea; Apple's PhotosPicker covers the library).
private struct CameraPicker: UIViewControllerRepresentable {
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
    @Environment(\.scenePhase) private var scenePhase
    var pieces = 140
    private let duration: TimeInterval = 3.6

    var body: some View {
        TimelineView(.animation(paused: start == nil || scenePhase != .active)) { context in
            Canvas { canvas, size in
                guard let start else { return }
                draw(canvas, size: size, elapsed: context.date.timeIntervalSince(start))
            }
        }
        .task(id: trigger) {
            guard trigger > 0, scenePhase == .active else { start = nil; return }
            start = .now
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            guard !Task.isCancelled else { return }
            start = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { start = nil }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func draw(_ canvas: GraphicsContext, size: CGSize, elapsed t: Double) {
        guard t >= 0, t < duration, !colors.isEmpty, pieces > 0 else { return }
        let width = Double(size.width), height = Double(size.height)
        let decay = (1.0 - exp(-1.9 * t)) / 1.9
        let fade = min(1.0, max(0.0, (duration - t) / 0.6))
        for index in 0..<pieces {
            let left = index.isMultiple(of: 2)
            let direction: Double = left ? 1.0 : -1.0
            let startX = width * (left ? 0.05 : 0.95)
            let speedX = width * (0.08 + 0.6 * random(index, 2)) * direction
            let speedY = -height * (0.5 + 0.9 * random(index, 3))
            let sway = sin(t * (2 + 2 * random(index, 10)) + random(index, 11) * 6) * 14
            let x = startX + speedX * decay + sway
            let fall = height * (0.12 + 0.06 * random(index, 12)) * t
            let acceleration = 0.025 * height * t * t
            let y = height * 0.72 + speedY * decay + fall + acceleration
            let flip = cos(t * (4 + 6 * random(index, 4)) + random(index, 5) * Double.pi)
            let spinDirection: Double = random(index, 7) > 0.5 ? 1 : -1
            let spin = Angle.radians(t * (2 + 4 * random(index, 6)) * spinDirection)
            let w = CGFloat(8 + 6 * random(index, 8)), h = CGFloat(12 + 8 * random(index, 9))
            let color = colors[min(Int(random(index, 13) * Double(colors.count)), colors.count - 1)]
            var piece = canvas
            piece.opacity = fade
            piece.translateBy(x: CGFloat(x), y: CGFloat(y))
            piece.rotate(by: spin)
            piece.scaleBy(x: 1, y: CGFloat(max(0.15, abs(flip))))
            let bounds = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            let shape: SwiftUI.Path
            switch index % 3 {
            case 0: shape = SwiftUI.Path(bounds)
            case 1: shape = SwiftUI.Path(ellipseIn: CGRect(x: -w / 2, y: -w / 2, width: w, height: w))
            default: shape = SparkleShape().path(in: CGRect(x: -h / 2, y: -h / 2, width: h, height: h))
            }
            piece.fill(shape, with: .color(color))
        }
    }

    private func random(_ index: Int, _ salt: Double) -> Double {
        let value = sin(Double(index) * 12.9898 + salt * 78.233) * 43_758.5453
        return value - value.rounded(.down)
    }
}
