import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Paging (widgets cannot scroll, so the large one pages instead)

enum ReminderPage {
    static let perPage = 5
    private static let key = "reminderPage"

    static var current: Int {
        get { UserDefaults.standard.integer(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func pageCount(_ total: Int) -> Int { max(1, (total + perPage - 1) / perPage) }
}

/// Runs in the widget extension when ▲/▼ is tapped, then the widget reloads.
struct PageIntent: AppIntent {
    static var title: LocalizedStringResource = "Change reminder page"

    @Parameter(title: "Step") var step: Int

    init() {}
    init(step: Int) { self.step = step }

    func perform() async throws -> some IntentResult {
        let pages = ReminderPage.pageCount(Snapshot.mock().reminders.count)
        ReminderPage.current = min(max(ReminderPage.current + step, 0), pages - 1)
        return .result()
    }
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    var page: Int = 0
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
        let snapshot = Snapshot.mock(now: now)
        let page = min(ReminderPage.current, ReminderPage.pageCount(snapshot.reminders.count) - 1)
        completion(Timeline(entries: [Entry(date: now, snapshot: snapshot, page: page)],
                            policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

// MARK: - Widget

struct ZironWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZironWidget", provider: Provider()) { entry in
            ZironWidgetView(entry: entry)
        }
        .configurationDisplayName("Ziron")
        .description("Service status and upcoming reminders.")
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryRectangular])
    }
}

@main
struct ZironWidgetBundle: WidgetBundle {
    var body: some Widget { ZironWidget() }
}

// MARK: - Views

struct ZironWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View {
        switch family {
        case .systemLarge:
            LargeView(s: entry.snapshot, page: entry.page)
                .containerBackground(.fill.tertiary, for: .widget)
        case .accessoryRectangular:
            LockRectView(s: entry.snapshot)
                .containerBackground(.clear, for: .widget)
        default:
            MediumView(s: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "ziron://reminders"))
        }
    }
}

private struct StatusBadge: View {
    let s: Snapshot
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: s.allUp ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(s.allUp ? .green : .red)
            Text("\(s.servicesUp)/\(s.total) up").font(.headline)
        }
    }
}

private struct ReminderRow: View {
    let r: Snapshot.Reminder
    var body: some View {
        HStack(spacing: 8) {
            Text(r.time, style: .time)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)
            Text(r.title).font(.caption).lineLimit(1)
        }
    }
}

/// Home Screen 2:1
private struct MediumView: View {
    let s: Snapshot
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                StatusBadge(s: s)
                if let down = s.servicesDown.first {
                    Text(down).font(.caption).foregroundStyle(.red).lineLimit(1)
                }
                Text("\(s.servicesPaused) paused").font(.caption2).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(s.updatedAt, style: .time).font(.caption2).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                Label("Upcoming", systemImage: "bell").font(.caption.bold())
                ForEach(s.reminders.prefix(3)) { ReminderRow(r: $0) }
                if s.reminders.count > 3 {
                    Text("+\(s.reminders.count - 3) more").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Home Screen 2:2
private struct LargeView: View {
    let s: Snapshot
    let page: Int

    private var pages: Int { ReminderPage.pageCount(s.reminders.count) }
    private var shown: ArraySlice<Snapshot.Reminder> {
        let start = page * ReminderPage.perPage
        return s.reminders[start..<min(start + ReminderPage.perPage, s.reminders.count)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                StatusBadge(s: s)
                Spacer()
                Text("\(s.servicesPaused) paused").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(s.servicesDown, id: \.self) { name in
                Label(name, systemImage: "xmark.octagon.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
            Divider()
            HStack {
                Label("Reminders", systemImage: "bell").font(.subheadline.bold())
                Spacer()
                Text("\(page + 1)/\(pages)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                Button(intent: PageIntent(step: -1)) { Image(systemName: "chevron.up") }
                    .disabled(page == 0)
                Button(intent: PageIntent(step: 1)) { Image(systemName: "chevron.down") }
                    .disabled(page >= pages - 1)
            }
            .buttonStyle(.plain)
            .font(.subheadline)
            ForEach(shown) { r in
                HStack {
                    ReminderRow(r: r)
                    Spacer()
                    Text(r.time, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Text("Updated \(s.updatedAt.formatted(date: .omitted, time: .shortened))")
                Spacer()
                Link(destination: URL(string: "ziron://reminders")!) {
                    Text("See all \(s.reminders.count) ›")
                }
            }
            .font(.caption2).foregroundStyle(.tertiary)
        }
    }
}

/// Lock Screen (vibrant, monochrome)
private struct LockRectView: View {
    let s: Snapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: s.allUp ? "checkmark.circle" : "exclamationmark.triangle.fill")
                Text(s.allUp ? "\(s.servicesUp) up" : "\(s.servicesDown.count) down · \(s.servicesUp) up")
                    .font(.headline)
            }
            .widgetAccentable()
            if let next = s.reminders.first {
                Text("\(next.time.formatted(date: .omitted, time: .shortened)) \(next.title)")
                    .font(.caption).lineLimit(1)
                Text(next.time, style: .relative).font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Previews

#Preview("Medium", as: .systemMedium) { ZironWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
#Preview("Large", as: .systemLarge) { ZironWidget() } timeline: {
    Entry(date: .now, snapshot: .mock(), page: 0)
    Entry(date: .now, snapshot: .mock(), page: 1)
}
#Preview("Lock", as: .accessoryRectangular) { ZironWidget() } timeline: { Entry(date: .now, snapshot: .mock()) }
