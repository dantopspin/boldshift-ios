import ActivityKit
import SwiftUI
import WidgetKit

private struct TodayEntry: TimelineEntry { let date: Date }

private struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        completion(Timeline(entries: [TodayEntry(date: .now)], policy: .never))
    }
}

/// A privacy-safe doorway, not a claim about saved progress. No App Group or
/// secondary writer is required; tapping opens the protected application.
private struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BoldShiftToday", provider: TodayProvider()) { _ in
            VStack(alignment: .leading, spacing: Space.close) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(StepSurface.flame)
                    .font(.title)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Text("One small step").font(.headline)
                Text("Open your climb").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(.background, for: .widget)
            .widgetURL(StepSurface.climbURL)
            .accessibilityElement(children: .combine)
        }
        .configurationDisplayName("Today's step")
        .description("A quiet shortcut to your climb. No private information appears.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct StepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StepActivityAttributes.self) { context in
            HStack(spacing: Space.beside) {
                Image(systemName: "flame.fill").foregroundStyle(StepSurface.flame).font(.title2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.tight) {
                    Text(context.isStale ? "Ready when you are" : "Your step is in progress").font(.caption)
                        .foregroundStyle(.secondary)
                    Text(context.isStale ? "Open BoldShift" : context.state.title)
                        .font(.headline).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").accessibilityHidden(true)
            }
            .padding(Inset.button)
            .widgetURL(StepSurface.climbURL)
            .accessibilityElement(children: .combine)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "flame.fill").foregroundStyle(StepSurface.flame)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.isStale ? "Open BoldShift" : context.state.title)
                        .font(.headline).lineLimit(2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Open your climb").font(.caption).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "flame.fill").foregroundStyle(StepSurface.flame)
            } compactTrailing: {
                Image(systemName: context.isStale ? "arrow.up.right" : "mountain.2")
            } minimal: {
                Image(systemName: "flame.fill").foregroundStyle(StepSurface.flame)
            }
            .widgetURL(StepSurface.climbURL)
        }
    }
}

@main
struct BoldShiftWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        StepLiveActivity()
    }
}
