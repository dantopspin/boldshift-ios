import ActivityKit
import SwiftUI
import WidgetKit

private let openClimb = URL(string: "boldshift://climb")

private struct PracticeEntry: TimelineEntry {
    let date: Date
}

private struct PracticeProvider: TimelineProvider {
    func placeholder(in context: Context) -> PracticeEntry { PracticeEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (PracticeEntry) -> Void) {
        completion(PracticeEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PracticeEntry>) -> Void) {
        // Generic content needs no scheduled reads or reloads.
        completion(Timeline(entries: [PracticeEntry(date: .now)], policy: .never))
    }
}

private struct PracticeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BoldShift.Practice", provider: PracticeProvider()) { _ in
            VStack(alignment: .leading, spacing: 8) {
                Label("BoldShift", systemImage: "flame.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text("One small step.").font(.headline)
                Text("Practice when you're ready.").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.accentColor.opacity(0.08) }
            .widgetURL(openClimb)
        }
        .configurationDisplayName("Practice reminder")
        .description("A private, generic reminder. Opens BoldShift.")
        .supportedFamilies([.systemSmall])
    }
}

private struct PracticeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PracticeActivityAttributes.self) { context in
            HStack {
                Image(systemName: "flame.fill").font(.title2).accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text("BoldShift").font(.headline)
                    Text(context.isStale ? "Open BoldShift" : "Practice at your pace")
                        .font(.subheadline)
                }
                Spacer()
                Image(systemName: "arrow.up.right").accessibilityHidden(true)
            }
            .padding()
            .widgetURL(openClimb)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "flame.fill").accessibilityLabel("BoldShift")
                }
                DynamicIslandExpandedRegion(.center) {
                    Text("BoldShift").font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.isStale ? "Open BoldShift" : "One step at your pace.")
                }
            } compactLeading: {
                Image(systemName: "flame.fill").accessibilityLabel("BoldShift")
            } compactTrailing: {
                Text(context.isStale ? "Open" : "Practice").font(.caption)
            } minimal: {
                Image(systemName: "flame.fill").accessibilityLabel("BoldShift")
            }
            .widgetURL(openClimb)
        }
    }
}

@main
struct BoldShiftWidgets: WidgetBundle {
    var body: some Widget {
        PracticeWidget()
        PracticeLiveActivity()
    }
}
