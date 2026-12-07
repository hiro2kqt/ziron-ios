import SwiftUI
import WidgetKit

@main
struct ZironApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .onOpenURL { url in
                    if url.host == "mail" { model.scrollTarget = .mail }
                    if url.host == "reminders" { model.scrollTarget = .reminders }
                }
        }
    }
}

// MARK: - Model

enum ScrollTarget: Hashable { case reminders, mail }

@MainActor
@Observable
final class AppModel {
    var token: String? = TokenStore.load()
    var snapshot: Snapshot? = SnapshotCache.load()
    var loading = false
    var error: String?
    var scrollTarget: ScrollTarget?
    private var lastFetch: Date?

    var connected: Bool { token != nil }

    func refresh(force: Bool = false) async {
        guard let token else { return }
        // Server allows one request per 200 ms
        if !force, let lastFetch, Date().timeIntervalSince(lastFetch) < 0.3 { return }
        loading = true
        defer { loading = false }
        do {
            snapshot = try await ZironAPI.fetch(token: token)
            lastFetch = Date()
            error = nil
            doneActions = []
        } catch {
            self.error = error.localizedDescription
            if (error as? APIError) == .unauthorized { self.error = APIError.unauthorized.errorDescription }
        }
    }

    /// Action ids being sent / already done (until the next refresh)
    var runningActions: Set<String> = []
    var doneActions: Set<String> = []
    var toast: String?

    /// A reminder button: same effect as the button in Telegram, and the bot
    /// answers there too
    func perform(_ action: Snapshot.Reminder.Action) async {
        guard let token, !runningActions.contains(action.id) else { return }
        runningActions.insert(action.id)
        defer { runningActions.remove(action.id) }
        do {
            let text = try await ZironAPI.perform(actionID: action.id, token: token)
            doneActions.insert(action.id)
            showToast(text ?? "Done")
            WidgetCenter.shared.reloadAllTimelines()
            // The server needs 200 ms between requests
            try? await Task.sleep(nanoseconds: 300_000_000)
            await refresh(force: true)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func showToast(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if toast == text { toast = nil }
        }
    }

    /// Check the token against the server before keeping it
    func connect(_ raw: String) async -> String? {
        let candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard TokenStore.looksValid(candidate) else { return "This does not look like a Ziron token." }
        loading = true
        defer { loading = false }
        do {
            snapshot = try await ZironAPI.fetch(token: candidate)
            lastFetch = Date()
        } catch {
            return error.localizedDescription
        }
        guard TokenStore.save(candidate) else { return "Could not save the token in the Keychain." }
        token = candidate
        error = nil
        WidgetCenter.shared.reloadAllTimelines()
        return nil
    }

    func disconnect() {
        TokenStore.delete()
        SnapshotCache.clear()
        token = nil
        snapshot = nil
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Theme

enum Theme {
    static let accent = Color(red: 0.45, green: 0.55, blue: 1.0)
    static let background = LinearGradient(
        colors: [Color(red: 0.09, green: 0.10, blue: 0.17), Color(red: 0.04, green: 0.04, blue: 0.07)],
        startPoint: .top, endPoint: .bottom)
    static let card = Color.white.opacity(0.06)
    static let stroke = Color.white.opacity(0.08)

    static func category(_ c: String) -> (icon: String, color: Color) {
        switch c {
        case "exam": ("graduationcap.fill", .pink)
        case "deadline": ("clock.badge.exclamationmark.fill", .orange)
        case "registration": ("person.crop.circle.badge.plus", .green)
        case "assignment": ("doc.text.fill", .purple)
        case "course": ("book.fill", .teal)
        case "announcement": ("megaphone.fill", .yellow)
        default: ("envelope.fill", .gray)
        }
    }
}

private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke))
    }
}

extension View {
    func card() -> some View { modifier(Card()) }
}

// MARK: - Root

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if model.connected {
                HomeView()
            } else {
                ConnectView()
            }
        }
        .animation(.easeInOut, value: model.connected)
    }
}

// MARK: - Connect (token entry)

struct ConnectView: View {
    @Environment(AppModel.self) private var model
    @State private var token = ""
    @State private var message: String?
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(22)
                        .background(Circle().fill(Theme.card))
                    Text("Connect Ziron").font(.largeTitle.bold())
                    Text("Your reminders and important mail, on the Home Screen.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 40)

                VStack(alignment: .leading, spacing: 14) {
                    Step(number: 1, text: "Send /create_token to the Ziron bot in a private chat.")
                    Step(number: 2, text: "Tap the token in the reply to copy it.")
                    Step(number: 3, text: "Paste it below.")
                }
                .card()

                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "key.fill").foregroundStyle(.secondary)
                        SecureField("Token", text: $token)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focused)
                            .submitLabel(.go)
                            .onSubmit(connect)
                        PasteButton(payloadType: String.self) { strings in
                            token = strings.first ?? ""
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                    .padding(12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.stroke))

                    if let message {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button(action: connect) {
                        HStack {
                            if model.loading { ProgressView().tint(.white) }
                            Text(model.loading ? "Checking…" : "Connect").bold()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 14))
                    .controlSize(.large)
                    .disabled(token.isEmpty || model.loading)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func connect() {
        focused = false
        Task {
            message = await model.connect(token)
            if message == nil { token = "" }
        }
    }
}

private struct Step: View {
    let number: Int
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.footnote.bold())
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.accent.opacity(0.25)))
            Text(text).font(.callout)
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var openMail: Snapshot.Mail?
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        HeroCard(snapshot: model.snapshot)

                        if let error = model.error {
                            Label(error, systemImage: "wifi.exclamationmark")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .card()
                        }

                        RemindersSection(reminders: model.snapshot?.upcoming(at: .now) ?? [])
                            .id(ScrollTarget.reminders)

                        MailSection(mails: model.snapshot?.mails ?? []) { openMail = $0 }
                            .id(ScrollTarget.mail)

                        if let at = model.snapshot?.generatedAt {
                            Text("Updated \(at.formatted(.relative(presentation: .named)))")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30)
                }
                .refreshable { await model.refresh(force: true) }
                .onChange(of: model.scrollTarget) { _, target in
                    guard let target else { return }
                    withAnimation { proxy.scrollTo(target, anchor: .top) }
                    model.scrollTarget = nil
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Ziron")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill") }
                }
            }
            .overlay(alignment: .bottom) {
                if let toast = model.toast {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(Theme.stroke))
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.35), value: model.toast)
            .sheet(item: $openMail) { MailDetail(mail: $0) }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        .task { await model.refresh() }
    }
}

private struct HeroCard: View {
    let snapshot: Snapshot?

    var body: some View {
        let next = snapshot?.upcoming(at: .now).first
        VStack(alignment: .leading, spacing: 14) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.8))
            if let next {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next").font(.caption.bold()).foregroundStyle(.white.opacity(0.7))
                    Text(next.title).font(.title3.bold()).lineLimit(2)
                    Text(next.at, style: .relative)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                }
            } else {
                Text("Nothing coming up").font(.title3.bold())
            }
            HStack(spacing: 10) {
                Stat(icon: "bell.fill", value: snapshot?.reminders.count ?? 0, label: "reminders")
                Stat(icon: "envelope.fill", value: snapshot?.mailsToday ?? 0, label: "mail today")
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            LinearGradient(colors: [Theme.accent, Color.purple.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Theme.accent.opacity(0.35), radius: 20, y: 10)
        .padding(.top, 6)
    }
}

private struct Stat: View {
    let icon: String
    let value: Int
    let label: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text("\(value)").bold().monospacedDigit()
            Text(label).foregroundStyle(.white.opacity(0.8))
        }
        .font(.footnote)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(0.18), in: Capsule())
    }
}

private struct SectionTitle: View {
    let title: String
    let icon: String
    let count: Int
    var body: some View {
        HStack {
            Label(title, systemImage: icon).font(.headline)
            Spacer()
            Text("\(count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}

// MARK: Reminders

private struct RemindersSection: View {
    let reminders: [Snapshot.Reminder]

    var body: some View {
        let cal = Calendar.current
        let today = reminders.filter { cal.isDateInToday($0.at) }
        let later = reminders.filter { !cal.isDateInToday($0.at) }
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Reminders", icon: "bell.fill", count: reminders.count)
            if reminders.isEmpty {
                Empty(text: "Nothing scheduled until tomorrow night.")
            }
            if !today.isEmpty { ReminderGroup(title: "Today", items: today) }
            if !later.isEmpty { ReminderGroup(title: "Tomorrow", items: later) }
        }
    }
}

private struct ReminderGroup: View {
    let title: String
    let items: [Snapshot.Reminder]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .padding(.bottom, 8)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, r in
                ReminderRow(reminder: r, isLast: index == items.count - 1)
            }
        }
        .card()
    }
}

private struct ReminderRow: View {
    let reminder: Snapshot.Reminder
    let isLast: Bool
    @State private var expanded = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(reminder.at, style: .time)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 50, alignment: .leading)
            VStack(spacing: 0) {
                Circle().fill(Theme.accent).frame(width: 8, height: 8).padding(.top, 6)
                if !isLast {
                    Rectangle().fill(Theme.stroke).frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title).font(.subheadline).lineLimit(expanded ? nil : 2)
                if expanded && reminder.message != reminder.title {
                    Text(reminder.message).font(.footnote).foregroundStyle(.secondary)
                }
                if reminder.more > 0 {
                    Label("\(reminder.more) more time\(reminder.more == 1 ? "" : "s")", systemImage: "repeat")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                // One Done button: Telegram labels ("✅ Taken", "Checked") all mean done
                if let action = reminder.actions?.first {
                    ActionButton(action: action).padding(.top, 4)
                }
            }
            .padding(.bottom, isLast ? 0 : 14)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { expanded.toggle() } }
    }
}

private struct ActionButton: View {
    @Environment(AppModel.self) private var model
    let action: Snapshot.Reminder.Action

    var body: some View {
        let running = model.runningActions.contains(action.id)
        let done = model.doneActions.contains(action.id)
        Button {
            Task { await model.perform(action) }
        } label: {
            HStack(spacing: 6) {
                if running {
                    ProgressView().controlSize(.small).tint(.green)
                } else {
                    Image(systemName: done ? "checkmark.circle.fill" : "checkmark.circle")
                }
                Text(done ? "Done" : "Mark as done")
            }
            .font(.subheadline.bold())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .foregroundStyle(done ? Color.white : Color.green)
            .background(done ? Color.green : Color.green.opacity(0.15),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(running || done)
        .animation(.snappy, value: done)
        .sensoryFeedback(.success, trigger: done)
    }
}

// MARK: Mail

private struct MailSection: View {
    let mails: [Snapshot.Mail]
    let open: (Snapshot.Mail) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Important mail", icon: "envelope.fill", count: mails.count)
            if mails.isEmpty {
                Empty(text: "No important mail this week.")
            }
            ForEach(mails) { m in
                Button { open(m) } label: { MailCard(mail: m) }
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct MailCard: View {
    let mail: Snapshot.Mail

    var body: some View {
        let style = Theme.category(mail.category)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: style.icon)
                .font(.subheadline)
                .foregroundStyle(style.color)
                .frame(width: 34, height: 34)
                .background(style.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(mail.sender).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Text(mail.receivedAt.formatted(.relative(presentation: .named)))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(mail.subject).font(.subheadline.bold()).lineLimit(2)
                Text(mail.summary).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                if let due = Deadline.label(mail.deadline) {
                    DueChip(text: due)
                }
            }
        }
        .card()
    }
}

private struct DueChip: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "calendar.badge.clock")
            .font(.caption.bold())
            .foregroundStyle(.orange)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.orange.opacity(0.15), in: Capsule())
    }
}

private struct MailDetail: View {
    let mail: Snapshot.Mail
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let style = Theme.category(mail.category)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(mail.category.capitalized, systemImage: style.icon)
                        .font(.caption.bold())
                        .foregroundStyle(style.color)
                    Text(mail.subject).font(.title2.bold())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(mail.sender).font(.subheadline)
                        Text(mail.receivedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let due = mail.deadlineDate {
                        DueChip(text: "Due " + due.formatted(date: .complete, time: mail.deadline?.count ?? 0 > 10 ? .shortened : .omitted))
                    }
                    Text(mail.summary).font(.body).card()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }
}

private struct Empty: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemove = false

    var body: some View {
        NavigationStack {
            List {
                Section("Connection") {
                    LabeledContent("Server", value: ZironAPI.baseURL.host ?? "")
                    LabeledContent("Token", value: "••••" + String((model.token ?? "").suffix(6)))
                }
                Section {
                    Button("Reload widgets", systemImage: "arrow.clockwise") {
                        WidgetCenter.shared.reloadAllTimelines()
                    }
                    Button("Remove token", systemImage: "key.slash", role: .destructive) {
                        confirmRemove = true
                    }
                } footer: {
                    Text("To revoke a token for good, remove it on the server as well.")
                }
                Section("About") {
                    LabeledContent("Version",
                                   value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Remove the token from this iPhone?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    model.disconnect()
                    dismiss()
                }
            }
        }
    }
}
