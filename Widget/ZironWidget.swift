import SwiftUI
import WidgetKit

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, snapshot: .mock())
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: .mock()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date.now
        completion(Timeline(entries: [Entry(date: now, snapshot: .mock(now: now))],
                            policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

// MARK: - Widget (Home Screen 2:1 only)

struct ZironWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZironWidget", provider: Provider()) { entry in
            MediumView(s: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "ziron://reminders"))
        }
        .configurationDisplayName("Ziron")
        .description("Upcoming reminders and important mail.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct ZironWidgetBundle: WidgetBundle {
    var body: some Widget { ZironWidget() }
}

// MARK: - View

private struct MediumView: View {
    let s: Snapshot
    private let maxReminders = 3
    private let maxMails = 2

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Upcoming", systemImage: "bell").font(.caption.bold())
                if s.reminders.isEmpty {
                    Text("Nothing scheduled").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(s.reminders.prefix(maxReminders)) { r in
                    HStack(spacing: 6) {
                        Text(r.at, style: .time)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(r.title).font(.caption).lineLimit(1)
                    }
                }
                if s.reminders.count > maxReminders {
                    Text("+\(s.reminders.count - maxReminders) more").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Label("Mail", systemImage: "envelope").font(.caption.bold())
                if s.mails.isEmpty {
                    Text("No important mail").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(s.mails.prefix(maxMails)) { m in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.subject).font(.caption).lineLimit(2)
                        Text(m.deadline.map { "Due \($0)" } ?? m.from)
                            .font(.caption2)
                            .foregroundStyle(m.deadline == nil ? Color.secondary : Color.orange)
                            .lineLimit(1)
                    }
                }
                if s.mails.count > maxMails {
                    Text("+\(s.mails.count - maxMails) more").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview(as: .systemMedium) { ZironWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
