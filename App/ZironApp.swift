import SwiftUI
import WidgetKit

@main
struct ZironApp: App {
    @State private var showReminders = false

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 16) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green)
                Text("Ziron widget POC").font(.title2.bold())
                Text("Home Screen: long press > Edit > Add Widget > Ziron.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Reload widgets") { WidgetCenter.shared.reloadAllTimelines() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            // Opened by tapping the widget
            .onOpenURL { url in if url.scheme == "ziron" { showReminders = true } }
            .sheet(isPresented: $showReminders) { RemindersList() }
        }
    }
}

private struct RemindersList: View {
    private let snapshot = Snapshot.mock()
    var body: some View {
        NavigationStack {
            List {
                Section("Reminders") {
                    ForEach(snapshot.reminders) { r in
                        HStack {
                            Text(r.at, style: .time).monospacedDigit().foregroundStyle(.secondary)
                            Text(r.title)
                            if r.more > 0 { Spacer(); Text("+\(r.more)").foregroundStyle(.secondary) }
                        }
                    }
                }
                Section("Mail") {
                    ForEach(snapshot.mails) { m in
                        VStack(alignment: .leading) {
                            Text(m.subject)
                            Text(m.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Ziron")
        }
    }
}
