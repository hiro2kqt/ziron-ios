import SwiftUI
import WidgetKit

// Two Home Screen widgets, both 2:1, meant to be stacked:
//   1. Reminders, with today's important mail count in the corner
//   2. Important mail, short summaries
// plus a Lock Screen widget: next reminder and today's mail count.

// MARK: - Data

/// Both widgets run in this one extension process: share one request so the
/// two of them do not trip the server's rate limit.
actor SnapshotLoader {
    static let shared = SnapshotLoader()
    private var inFlight: Task<Snapshot, Error>?
    private var last: (at: Date, snapshot: Snapshot)?

    func load() async throws -> Snapshot {
        if let last, Date().timeIntervalSince(last.at) < 60 { return last.snapshot }
        if let inFlight { return try await inFlight.value }
        guard let token = TokenStore.load() else { throw APIError.noToken }
        let task = Task { try await ZironAPI.fetch(token: token) }
        inFlight = task
        defer { inFlight = nil }
        let snapshot = try await task.value
        last = (Date(), snapshot)
        return snapshot
    }
}

enum Problem: Equatable {
    case noToken, badToken, offline
}

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    var problem: Problem? = nil
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, snapshot: .mock())
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if context.isPreview {
            completion(Entry(date: .now, snapshot: SnapshotCache.load() ?? .mock()))
            return
        }
        Task { completion(await current()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let first = await current()
            var entries = [first]
            // Extra entries at the next reminder times, so a passed reminder
            // drops off without a new request
            if let s = first.snapshot, first.problem == nil {
                for r in s.widgetReminders(at: first.date).prefix(8) where r.at > first.date {
                    entries.append(Entry(date: r.at.addingTimeInterval(60), snapshot: s))
                }
            }
            completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }

    private func current() async -> Entry {
        do {
            return Entry(date: .now, snapshot: try await SnapshotLoader.shared.load())
        } catch APIError.noToken {
            return Entry(date: .now, snapshot: nil, problem: .noToken)
        } catch APIError.unauthorized {
            return Entry(date: .now, snapshot: nil, problem: .badToken)
        } catch {
            // Offline or rate limited: last good data, marked stale
            return Entry(date: .now, snapshot: SnapshotCache.load(), problem: .offline)
        }
    }
}

// MARK: - Widgets

struct RemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZironReminders", provider: Provider()) { entry in
            WidgetShell(entry: entry) { s in RemindersView(s: s, now: entry.date) }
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
            WidgetShell(entry: entry) { s in MailView(s: s) }
                .widgetURL(URL(string: "ziron://mail"))
        }
        .configurationDisplayName("Ziron Mail")
        .description("Important mail in short.")
        .supportedFamilies([.systemMedium])
    }
}

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZironLock", provider: Provider()) { entry in
            LockView(entry: entry)
                .containerBackground(.clear, for: .widget)
                .widgetURL(URL(string: "ziron://reminders"))
        }
        .configurationDisplayName("Ziron")
        .description("Next reminder and today's important mail.")
        .supportedFamilies([.accessoryRectangular])
    }
}

@main
struct ZironWidgetBundle: WidgetBundle {
    var body: some Widget {
        RemindersWidget()
        MailWidget()
        LockWidget()
    }
}

// MARK: - Views

/// Background, plus the states without data
private struct WidgetShell<Content: View>: View {
    let entry: Entry
    @ViewBuilder let content: (Snapshot) -> Content

    var body: some View {
        Group {
            if let s = entry.snapshot {
                content(s)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: entry.problem == .badToken ? "key.slash" : "key")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(entry.problem == .badToken ? "Token rejected" : entry.problem == .offline ? "Offline" : "Not connected")
                        .font(.subheadline.bold())
                    Text(entry.problem == .offline ? "Will retry soon" : "Open Ziron to add a token")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.11, green: 0.12, blue: 0.20), Color(red: 0.07, green: 0.07, blue: 0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .environment(\.colorScheme, .dark)
    }
}

private struct MailBadge: View {
    let count: Int
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "envelope.fill")
            Text("\(count)").monospacedDigit()
        }
        .font(.caption2.bold())
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(count > 0 ? Color.red : Color.white.opacity(0.12), in: Capsule())
        .foregroundStyle(count > 0 ? Color.white : Color.secondary)
    }
}

private struct Header: View {
    let title: String
    let icon: String
    let mailsToday: Int
    var body: some View {
        HStack {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Spacer()
            MailBadge(count: mailsToday)
        }
    }
}

/// Widget 1: reminders across the full width
private struct RemindersView: View {
    let s: Snapshot
    let now: Date
    private let maxRows = 4

    var body: some View {
        let items = s.widgetReminders(at: now)
        VStack(alignment: .leading, spacing: 7) {
            Header(title: "Upcoming", icon: "bell.fill", mailsToday: s.mailsToday)
            if items.isEmpty {
                Text("Nothing left until tomorrow").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(items.prefix(maxRows).enumerated()), id: \.element.id) { index, r in
                HStack(spacing: 8) {
                    Text(r.at, style: .time)
                        .font(.caption.monospacedDigit().weight(index == 0 ? .bold : .regular))
                        .foregroundStyle(index == 0 ? Color.accentColor : .secondary)
                        .frame(width: 46, alignment: .leading)
                    Text(r.title)
                        .font(.caption.weight(index == 0 ? .semibold : .regular))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if r.more > 0 {
                        Text("+\(r.more)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Widget 2: important mail, subject and short summary
private struct MailView: View {
    let s: Snapshot
    private let maxRows = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Header(title: "Important mail", icon: "envelope.fill", mailsToday: s.mailsToday)
            if s.mails.isEmpty {
                Text("No important mail").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(s.mails.prefix(maxRows)) { m in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(m.subject).font(.caption.bold()).lineLimit(1)
                        Spacer(minLength: 4)
                        if let due = Deadline.label(m.deadline) {
                            Text(due).font(.caption2.bold()).foregroundStyle(.orange)
                        }
                    }
                    Text(m.summary).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Lock Screen, rectangular: drawn by the system in one tint (vibrant)
private struct LockView: View {
    let entry: Entry

    var body: some View {
        if let s = entry.snapshot {
            let items = s.widgetReminders(at: entry.date)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "bell.fill")
                    if let next = items.first {
                        Text(next.at, style: .time).monospacedDigit()
                    } else {
                        Text("Free")
                    }
                    Spacer(minLength: 2)
                    Image(systemName: "envelope.fill")
                    Text("\(s.mailsToday)").monospacedDigit()
                }
                .font(.headline)
                .widgetAccentable()
                if let next = items.first {
                    Text(next.title).font(.caption).lineLimit(1)
                    if let after = items.dropFirst().first {
                        Text("\(after.at.formatted(date: .omitted, time: .shortened)) \(after.title)")
                            .font(.caption2).lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Nothing until tomorrow").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Label(entry.problem == .offline ? "Offline" : "Open Ziron", systemImage: "key")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview("Lock", as: .accessoryRectangular) { LockWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
#Preview("Reminders", as: .systemMedium) { RemindersWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
#Preview("Mail", as: .systemMedium) { MailWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
#Preview("No token", as: .systemMedium) { RemindersWidget() } timeline: { Entry(date: .now, snapshot: nil, problem: .noToken) }
