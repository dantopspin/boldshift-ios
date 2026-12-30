import SwiftUI

/// What BoldShift keeps and where, in plain words. It is in the app so it can be read offline;
/// `docs/PRIVACY_POLICY.md` is the same text for the web page the App Store needs. Change both together.
struct PrivacyPolicyView: View {
    private struct Part: Identifiable {
        let title: LocalizedStringKey
        let text: LocalizedStringKey
        let id: Int
    }
    private let parts: [Part] = [
        Part(title: "The short version",
             text: "BoldShift has no accounts, no ads, no tracking and no analytics. What you write stays on this iPhone, and in your own iPhone backups if you use them. We can't see it.", id: 0),
        Part(title: "What is saved on this iPhone",
             text: "The steps you finish, your answers, notes, photos, brave moments and settings, and your name and picture if you add them. Words you haven't saved yet are kept here too, until you save or discard them. iOS encrypts your progress while the phone is locked. It is part of your iPhone backups, so it can move with you to a new phone.", id: 1),
        Part(title: "Camera, photos and microphone",
             text: "Used only when you choose to add a photo or speak a note. Speech is turned into text on this iPhone. The sound isn't saved.", id: 2),
        Part(title: "Reminders and the Lock Screen",
             text: "Reminders are made on this iPhone. They can show words you wrote for them and, on the day after a step, the name of your next one, unless you turn that off or use App Lock; their other wording varies by day without tracking which reminders you open. If you keep a step on the Lock Screen, its title and number can be seen there. Widgets are generic by default. If you enable Home Screen progress, anyone viewing your Home Screen may see how many sparks you have (one for each step and brave moment) and whether you completed a step today. This optional local snapshot excludes your path, exercise titles, answers, ratings, and notes. Enabling App Lock, turning off the option or erasing data clears the snapshot; iOS can retain an older widget image temporarily. Lock Screen widgets do not show this progress.", id: 3),
        Part(title: "Purchases",
             text: "Apple handles payment. BoldShift learns only whether you have Pro, and never sees your card or Apple Account details.", id: 4),
        Part(title: "When something leaves this iPhone",
             text: "In your iPhone backups, which Apple or your computer keeps for you, and when you send something yourself: a backup file, your journal as text, a picture of your progress, or a message asking a friend to do a step with you. Backup files and journal text aren't encrypted by BoldShift, so keep them somewhere you trust. If you share analytics with app developers in iOS Settings, Apple may send us crash reports without your notes.", id: 5),
        Part(title: "Deleting everything",
             text: "Use Erase local data in You, or delete the app. Files you exported, older iPhone backups and Apple purchases stay until you remove them yourself.", id: 6),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                ScreenTitle("Privacy", subtitle: String(localized: "What BoldShift keeps, and where"))
                ForEach(parts) { part in
                    VStack(alignment: .leading, spacing: Space.close) {
                        Text(part.title).typography(.cardTitle).accessibilityAddTraits(.isHeader)
                        Text(part.text).typography(.body).foregroundStyle(Palette.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let url = ProLinks.privacy {
                    Link("Read this on the web", destination: url)
                        .typography(.label).frame(minHeight: Metrics.minTapTarget)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Inset.page)
            .padding(.bottom, Space.section)
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .brandPage()
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
    }
}

/// The last section of You: the papers, and which version this is.
struct AboutSection: View {
    let path: Path
    private var version: String {
        let info = Bundle.main.infoDictionary
        let number = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(number) (\(build))"
    }
    var body: some View {
        Section {
            NavigationLink { PrivacyPolicyView() } label: { RowLabel(kind: .lock, path: path, title: "Privacy policy") }
            Link(destination: ProLinks.terms) {
                HStack(spacing: Space.beside) {
                    RowLabel(kind: .write, path: path, title: "Terms of use")
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.disabledMark)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(Palette.ink)
            LabeledContent {
                Text(version).typography(.caption).foregroundStyle(Palette.inkSecondary)
            } label: {
                RowLabel(kind: .tent, path: path, title: "Version")
            }
        } header: { Eyebrow("About") }
    }
}
