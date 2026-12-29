import SwiftUI
import PhotosUI

// MARK: - You, as a profile (boards 130-132)

/// The person's picture, or Pip's face until there is one.
struct Avatar: View {
    let model: AppModel
    let size: CGFloat
    /// A picture just chosen, not saved yet.
    var draft: UIImage? = nil
    var hidesSaved = false
    @State private var saved: UIImage?
    @State private var savedKey: PhotoPreviewKey?
    @Environment(\.displayScale) private var displayScale

    private var key: PhotoPreviewKey? { hidesSaved ? nil : model.portraitKey(pixels: Int(size * displayScale)) }

    var body: some View {
        let key = key
        ZStack {
            if let draft {
                picture(draft)
            } else if let key {
                if savedKey == key, let saved { picture(saved) } else { Palette.cardMuted }
            } else {
                Palette.goldTint
                PipView(size: size * 0.9, part: .face)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: key) {
            guard let key else { saved = nil; savedKey = nil; return }
            let image = await model.portrait(for: key)
            guard !Task.isCancelled else { return }
            saved = image
            savedKey = key
        }
    }

    private func picture(_ image: UIImage) -> some View {
        Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size)
    }
}

/// Who they are, what it's for, and three numbers. Before anything is added, one button asks.
struct ProfileCard: View {
    let model: AppModel
    let profile: Profile
    let onAvatar: (CGRect) -> Void
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var person: Person { profile.person }
    /// The same count the climb shows: every step and brave moment, on every path.
    private var sparks: Int { Path.allCases.reduce(0) { $0 + profile.sparks(for: $1) } }
    private var camps: Int { Path.allCases.reduce(0) { $0 + min(profile.progress(for: $1).completedCount / 7, 8) } }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            let top = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.beside))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Inset.button))
            top {
                Avatar(model: model, size: Metrics.avatar)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onAvatar($0) }
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(person.name ?? String(localized: "Hello there")).typography(.title)
                        .accessibilityIdentifier("you.name")
                    Text(since).typography(.caption).foregroundStyle(Palette.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !person.isEmpty {
                    Button(action: onEdit) {
                        Image(systemName: "pencil").font(.headline.weight(.heavy))
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // the symbol stays inside its circle
                            .foregroundStyle(Palette.action(for: profile.selectedPath))
                            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                            .background(Palette.ground, in: Circle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("Edit profile")
                }
            }
            if person.isEmpty {
                Button("Add your name and photo", action: onEdit).buttonStyle(SecondaryFillStyle())
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let goal = person.goal {
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text("What I'm climbing for").typography(.caption).textCase(.uppercase).tracking(0.5)
                        .foregroundStyle(Palette.inkSecondary)
                    Text(goal).typography(.cardTitle)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            Divider()
            numbers
        }
        .padding(Inset.card)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
    }

    private var since: String {
        guard let first = profile.firstStepDay, let today = model.day(for: profile) else {
            return String(localized: "Your first step is waiting")
        }
        guard first < today, let date = model.date(for: profile, day: first) else { return String(localized: "Started today") }
        var style = Date.FormatStyle().day().month(.wide)
        if let zone = TimeZone(identifier: profile.timezoneID) { style.timeZone = zone }
        return String(localized: "Since \(date.formatted(style))")
    }

    private var numbers: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.beside))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.close))
        return layout {
            number(sparks, sparks == 1 ? "spark" : "sparks")
            if camps > 0 {
                number(camps, camps == 1 ? "camp" : "camps")
            } else {
                let left = 7 - profile.progress(for: profile.selectedPath).completedCount
                number(left, left == 1 ? "step to Camp 1" : "steps to Camp 1")
            }
            // Shown only while there is a run; a missed day is never pointed out.
            let days = model.daysInARow(for: profile)
            if days >= 2 { number(days, "days in a row") }
        }
    }

    private func number(_ value: Int, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center, spacing: 0) {
            Text("\(value)").typography(.title)
            Text(label).typography(.caption).foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .center)
        }
        .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
        .accessibilityElement(children: .combine)
    }
}

/// Photo, name and one line, all optional. Nothing is saved until Save.
struct ProfileEditor: View {
    let model: AppModel
    let person: Person
    let path: Path
    let onClose: () -> Void

    private enum Portrait { case saved, removed, loading, chosen(UIImage) }
    private enum Field { case name, goal }
    @State private var portrait = Portrait.saved
    @State private var name: String
    @State private var goal: String
    @State private var asking = false
    /// The picker and the camera join the page on the first tap. Attached from the start, they
    /// keep the sheet from growing to its measured height (iOS 26.2).
    @State private var usesPickers = false
    @State private var picking = false
    @State private var showingCamera = false
    @State private var item: PhotosPickerItem?
    @State private var problem: LocalizedStringKey?
    @State private var saving = false
    @FocusState private var field: Field?

    init(model: AppModel, person: Person, path: Path, onClose: @escaping () -> Void) {
        self.model = model
        self.person = person
        self.path = path
        self.onClose = onClose
        _name = State(initialValue: person.name ?? "")
        _goal = State(initialValue: person.goal ?? "")
    }

    private var draft: UIImage? { if case .chosen(let image) = portrait { image } else { nil } }
    private var isLoading: Bool { if case .loading = portrait { true } else { false } }
    private var hasPicture: Bool {
        switch portrait {
        case .saved: person.photoID != nil
        case .removed, .loading: false
        case .chosen: true
        }
    }
    private var hidesSaved: Bool { if case .saved = portrait { false } else { true } }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.peer) {
            picture.frame(maxWidth: .infinity)
            input("Name", text: $name, limit: Person.maximumName, field: .name)
                .textContentType(.givenName)
            input("What I'm climbing for", text: $goal, limit: Person.maximumGoal, field: .goal)
            Text(problem ?? "All optional. It stays on this iPhone and in your backups.")
                .typography(.caption)
                .foregroundStyle(problem == nil ? Palette.inkSecondary : Palette.emberText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            VStack(spacing: Space.close) {
                Button("Save") { save() }
                    .buttonStyle(PrimaryFillStyle(path: path))
                    .disabled(saving || isLoading || model.busy)
                QuietButton(title: "Not now", action: onClose).disabled(saving)
            }
        }
        .padding(.top, Space.beside)
        .task(id: item) {
            guard let item else { return }
            portrait = .loading
            problem = nil
            let data = try? await item.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            if let data, let image = FinishStepFlow.preview(data) {
                portrait = .chosen(Self.square(image))
            } else {
                portrait = .saved
                problem = "That photo couldn't be added. It may still be downloading from iCloud; try again or choose another."
            }
        }
    }

    private var picture: some View {
        Button { usesPickers = true; asking = true } label: {
            Avatar(model: model, size: Metrics.avatarLarge, draft: draft, hidesSaved: hidesSaved)
                .overlay { if isLoading { ProgressView() } }
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill").font(.footnote.weight(.bold))
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // the symbol stays inside its circle
                        .foregroundStyle(Palette.onAction)
                        .frame(width: 32, height: 32)
                        .background(Palette.action(for: path), in: Circle())
                        .overlay(Circle().strokeBorder(Palette.card, lineWidth: Stroke.selected))
                }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(hasPicture ? "Change photo" : "Add photo")
        .confirmationDialog("Your photo", isPresented: $asking) {
            Button("Choose photo", systemImage: "photo.on.rectangle") { item = nil; picking = true }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take photo", systemImage: "camera") { showingCamera = true }
            }
            if hasPicture {
                Button("Remove photo", systemImage: "trash", role: .destructive) { item = nil; portrait = .removed }
            }
        }
        .background {
            if usesPickers {
                Color.clear
                    .photosPicker(isPresented: $picking, selection: $item, matching: .images)
                    .fullScreenCover(isPresented: $showingCamera) {
                        CameraPicker { portrait = .chosen(Self.square($0)) }.ignoresSafeArea()
                    }
            }
        }
    }

    private func input(_ title: LocalizedStringKey, text: Binding<String>, limit: Int, field own: Field) -> some View {
        VStack(alignment: .leading, spacing: Space.close) {
            Text(title).typography(.label)
            TextField(title, text: text, prompt: Text(verbatim: ""))
                .typography(.body)
                .accessibilityLabel(Text(title))
                .focused($field, equals: own)
                .submitLabel(own == .name ? .next : .done)
                .onSubmit { field = own == .name ? .goal : nil }
                .padding(.horizontal, Inset.button)
                .frame(minHeight: Metrics.rowHeight)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.buttonRadius)
                    .strokeBorder(field == own ? Palette.action(for: path) : Palette.disabledMark,
                                  lineWidth: field == own ? Stroke.selected : Stroke.outline))
                .onChange(of: text.wrappedValue) { _, new in
                    if new.count > limit { text.wrappedValue = String(new.prefix(limit)) }
                }
        }
    }

    private func save() {
        let change: ProgressStore.PortraitChange
        switch portrait {
        case .saved: change = .keep
        case .removed: change = .remove
        case .loading: return
        case .chosen(let image):
            guard let data = FinishStepFlow.jpeg(image) else {
                problem = "That photo couldn't be saved. Choose another one."
                return
            }
            change = .replace(data)
        }
        field = nil
        saving = true
        problem = nil
        Task {
            let saved = await model.setPerson(name: name, goal: goal, portrait: change)
            saving = false
            if saved { onClose() } else { problem = "That couldn't be saved. Nothing was changed; try again." }
        }
    }

    /// The middle of the picture, no larger than a profile picture needs.
    private static func square(_ image: UIImage) -> UIImage {
        let short = min(image.size.width, image.size.height)
        guard short > 0 else { return image }
        let side = min(short, Metrics.avatarPixels), scale = side / short
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - image.size.width * scale) / 2, y: (side - image.size.height * scale) / 2,
                                  width: image.size.width * scale, height: image.size.height * scale))
        }
    }
}
