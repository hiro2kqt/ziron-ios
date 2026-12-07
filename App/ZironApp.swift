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
                Text("Home Screen: long press > Edit > Add Widget > Ziron.\nLock Screen: long press > Customize > add widget.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Reload widgets") { WidgetCenter.shared.reloadAllTimelines() }
                    .buttonStyle(.borderedProminent)
            }
            .padding()
            // Opened from the widget ("+N more" / "See all")
            .onOpenURL { url in if url.host == "reminders" { showReminders = true } }
            .sheet(isPresented: $showReminders) { RemindersList() }
        }
    }
}

private struct RemindersList: View {
    private let reminders = Snapshot.mock().reminders
    var body: some View {
        NavigationStack {
            List(reminders) { r in
                HStack {
                    Text(r.time, style: .time).monospacedDigit().foregroundStyle(.secondary)
                    Text(r.title)
                }
            }
            .navigationTitle("Reminders")
        }
    }
}
