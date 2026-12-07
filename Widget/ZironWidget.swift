import SwiftUI
import WidgetKit

// Two Home Screen widgets, both 2:1, meant to be stacked:
//   1. Reminders, with today's important mail count in the corner
//   2. Important mail, short summaries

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

// MARK: - Widgets

struct RemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZironReminders", provider: Provider()) { entry in
            RemindersView(s: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "ziron://reminders"))
        }
        .configurationDisplayName("Ziron Reminders")
        .description("Upcoming reminders and today's important mail count.")
        .supportedFamilies([.systemMedium])
    }
}

struct MailWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZironMail", provider: Provider()) { entry in
            MailView(s: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "ziron://mail"))
        }
        .configurationDisplayName("Ziron Mail")
        .description("Important mail in short.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct ZironWidgetBundle: WidgetBundle {
    var body: some Widget {
        RemindersWidget()
        MailWidget()
    }
}

// MARK: - Views

private struct MailBadge: View {
    let count: Int
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "envelope.fill")
            Text("\(count)").monospacedDigit()
        }
        .font(.caption.bold())
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(count > 0 ? Color.red : Color.secondary.opacity(0.3), in: Capsule())
        .foregroundStyle(count > 0 ? Color.white : Color.secondary)
    }
}

/// Widget 1: reminders across the full width
private struct RemindersView: View {
    let s: Snapshot
    private let maxRows = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Upcoming", systemImage: "bell").font(.caption.bold())
                Spacer()
                MailBadge(count: s.mailsToday)
            }
            if s.reminders.isEmpty {
                Text("Nothing scheduled").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(s.reminders.prefix(maxRows)) { r in
                HStack(spacing: 8) {
                    Text(r.at, style: .time)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .leading)
                    Text(r.title).font(.caption).lineLimit(1)
                    Spacer(minLength: 4)
                    if r.more > 0 {
                        Text("+\(r.more)").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Widget 2: important mail, subject and one-line summary
private struct MailView: View {
    let s: Snapshot
    private let maxRows = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Important mail", systemImage: "envelope").font(.caption.bold())
                Spacer()
                MailBadge(count: s.mailsToday)
            }
            if s.mails.isEmpty {
                Text("No important mail").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(s.mails.prefix(maxRows)) { m in
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(m.subject).font(.caption.bold()).lineLimit(1)
                        Spacer(minLength: 4)
                        if let due = m.deadline {
                            Text("Due \(due.prefix(10).suffix(5))")
                                .font(.caption2).foregroundStyle(.orange)
                        }
                    }
                    Text(m.summary).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

#Preview("Reminders", as: .systemMedium) { RemindersWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
#Preview("Mail", as: .systemMedium) { MailWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
