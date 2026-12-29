import ActivityKit
import SwiftUI
import WidgetKit

private extension WidgetFamily {
    var allowsPersonalProgress: Bool { self == .systemSmall || self == .systemMedium }
}

private struct TodayEntry: TimelineEntry {
    let date: Date
    var progress: WidgetProgressSnapshot.Display? = nil

    /// After midnight the day's state is unknown, and "Ready when you are" is true either way.
    func state(family: WidgetFamily, privacyRedacted: Bool) -> WidgetCard.State {
        guard let progress = progress?.visible(familyAllowsProgress: family.allowsPersonalProgress,
                                              privacyRedacted: privacyRedacted) else { return .shortcut }
        return progress.doneToday == true ? .done(sparks: progress.sparks) : .waiting(sparks: progress.sparks)
    }
}

private struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let now = Date.now
        completion(TodayEntry(date: now, progress: context.isPreview || !context.family.allowsPersonalProgress ? nil : snapshot()?.display(at: now)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date.now
        guard context.family.allowsPersonalProgress, let snapshot = snapshot() else {
            completion(Timeline(entries: [TodayEntry(date: now)], policy: .never))
            return
        }
        let entries = snapshot.timelineDates(from: now).map { TodayEntry(date: $0, progress: snapshot.display(at: $0)) }
        completion(Timeline(entries: entries, policy: .never))
    }
    private func snapshot() -> WidgetProgressSnapshot? {
        guard let url = WidgetProgressSnapshot.fileURL() else { return nil }
        return WidgetProgressSnapshot.read(at: url)
    }
}

/// Pip for system surfaces: in full colour, or as a shape where iOS tints everything.
private struct WidgetPip: View {
    let size: CGFloat
    @Environment(\.widgetRenderingMode) private var rendering
    var body: some View {
        PipArt(silhouette: rendering != .fullColor)
            .frame(width: size, height: size)
            .widgetAccentable()
            .accessibilityHidden(true)
    }
}

private struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var rendering
    private var state: WidgetCard.State {
        entry.state(family: family, privacyRedacted: redactionReasons.contains(.privacy))
    }
    var body: some View {
        content
            .containerBackground(for: .widget) {
                WidgetCard.Backdrop(state: state).privacySensitive(state != .shortcut)
            }
    }
    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                WidgetPip(size: PipSize.mini)
            }
            .accessibilityElement()
            .accessibilityLabel("Open your climb")
        case .accessoryRectangular:
            HStack(spacing: Space.close) {
                WidgetPip(size: PipSize.mini)
                words
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        default:
            WidgetCard(state: state, wide: family == .systemMedium,
                       silhouette: rendering != .fullColor)
                .privacySensitive(state != .shortcut)
                .widgetAccentable()
        }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text("One small step").font(.headline)
            Text("Open your climb").font(.caption).foregroundStyle(.secondary)
        }
        .minimumScaleFactor(0.8)
    }
}

/// Generic by default; the optional Home Screen projection is read-only.
/// Lock Screen families remain generic. Tapping opens the protected application.
private struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetProgressSnapshot.widgetKind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .widgetURL(StepSurface.stepURL)
        }
        .configurationDisplayName("Today's step")
        .description("Pip, one tap from today's step. Sparks are optional; the Lock Screen stays private.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct StepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StepActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: Space.beside) {
                HStack(spacing: Space.beside) {
                    WidgetPip(size: PipSize.mini)
                    StepWords(state: context.state, stale: context.isStale)
                    Spacer(minLength: 0)
                }
                if !context.isStale { StepLinks(key: context.attributes.key) }
            }
            .padding(Inset.button)
            .foregroundStyle(Palette.onAction)
            .activityBackgroundTint(Palette.activityGround)
            .activitySystemActionForegroundColor(Palette.onAction)
            .widgetURL(StepSurface.stepURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { WidgetPip(size: PipSize.mini) }
                DynamicIslandExpandedRegion(.center) {
                    StepWords(state: context.state, stale: context.isStale)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.isStale { StepLinks(key: context.attributes.key) }
                }
            } compactLeading: {
                WidgetPip(size: islandPip)
            } compactTrailing: {
                if let step = context.state.step, !context.isStale {
                    Text("Step \(step)").font(.caption.weight(.bold)).foregroundStyle(Palette.pipGlow)
                } else {
                    Image(systemName: "mountain.2").foregroundStyle(Palette.pipGlow).accessibilityLabel("Open BoldShift")
                }
            } minimal: {
                WidgetPip(size: islandPip)
            }
            .widgetURL(StepSurface.stepURL)
        }
    }
    /// The Dynamic Island's own height leaves room for no more.
    private let islandPip: CGFloat = 24
}

private struct StepWords: View {
    let state: StepActivityAttributes.ContentState
    let stale: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(stale ? "Ready when you are" : "Your step is in progress").font(.caption)
                .foregroundStyle(Palette.onAction.opacity(0.75))
            Text(stale ? String(localized: "Open BoldShift") : state.title)
                .font(.headline).lineLimit(2)
        }
        .foregroundStyle(Palette.onAction)
        .accessibilityElement(children: .combine)
    }
}

/// Links, not background actions: both open BoldShift, behind its lock if one is set.
private struct StepLinks: View {
    let key: String
    var body: some View {
        HStack(spacing: Space.close) {
            Link(destination: StepSurface.finishURL(for: key)) {
                label("I did it").foregroundStyle(Palette.activityGround)
                    .background(Palette.pipGlow, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            }
            Link(destination: StepSurface.stepURL) {
                label("See the step").foregroundStyle(Palette.onAction)
                    .background(Palette.onAction.opacity(0.16), in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
            }
        }
    }
    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.subheadline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
    }
}

@main
struct BoldShiftWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        StepLiveActivity()
    }
}
