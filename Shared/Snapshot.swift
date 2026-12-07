import Foundation

/// Response of GET /v1/widget.
struct Snapshot: Codable, Equatable {
    struct Reminder: Codable, Equatable, Identifiable {
        let at: Date
        let title: String
        let message: String
        /// Later times of the same schedule until the end of tomorrow
        let more: Int
        /// Every-day schedule (medication, smoke sensor): shown in the app only
        let routine: Bool?
        /// Done-style buttons, same as in Telegram (app only, not the widget)
        let actions: [Action]?

        struct Action: Codable, Equatable, Identifiable {
            let id: String
            let label: String
        }

        var id: String { "\(at.timeIntervalSince1970)|\(title)" }
    }

    struct Mail: Codable, Equatable, Identifiable {
        let id: String
        let receivedAt: Date
        let from: String
        let subject: String
        let summary: String
        let category: String
        let deadline: String?

        /// "Name <addr>" -> "Name", without quotes and "(via Moodle)"
        var sender: String {
            var name = from
            if let lt = name.firstIndex(of: "<") { name = String(name[..<lt]) }
            name = name.replacingOccurrences(of: "\"", with: "")
                .replacingOccurrences(of: "(via Moodle)", with: "")
                .trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? from : name
        }

        var deadlineDate: Date? { Deadline.parse(deadline) }
    }

    var mailsToday: Int
    var reminders: [Reminder]
    var mails: [Mail]
    var generatedAt: Date

    /// Reminders not yet due at `date`
    func upcoming(at date: Date) -> [Reminder] {
        reminders.filter { $0.at >= date.addingTimeInterval(-60) }
    }

    /// What the widgets show: upcoming, without the every-day routine ones
    func widgetReminders(at date: Date) -> [Reminder] {
        upcoming(at: date).filter { $0.routine != true }
    }
}

enum Deadline {
    /// "2026-12-13" or "2026-12-13T12:00", local time
    static func parse(_ value: String?) -> Date? {
        guard let value else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = value.count > 10 ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd"
        return f.date(from: String(value.prefix(16)))
    }

    /// "Due today", "Due tomorrow", "Due 13 Dec"
    static func label(_ value: String?) -> String? {
        guard let date = parse(value) else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Due today" }
        if cal.isDateInTomorrow(date) { return "Due tomorrow" }
        return "Due " + date.formatted(.dateTime.day().month(.abbreviated))
    }
}

extension Snapshot {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(s)"))
        }
        return d
    }()

    static func mock(now: Date = .now) -> Snapshot {
        let at = { (minutes: Double) in now.addingTimeInterval(minutes * 60) }
        let day = { (days: Double) in
            ISO8601DateFormatter.string(from: now.addingTimeInterval(days * 86400), timeZone: .current,
                                        formatOptions: [.withFullDate])
        }
        return Snapshot(
            mailsToday: 2,
            reminders: [
                .init(at: at(5), title: "Check the smoke sensor", message: "Check the smoke sensor (09:00)", more: 9, routine: true,
                      actions: [.init(id: "!act:done:smoke", label: "Checked")]),
                .init(at: at(25), title: "Take your medication", message: "Time to take your medication", more: 13, routine: true,
                      actions: [.init(id: "!act:done:med", label: "Taken")]),
                .init(at: at(260), title: "Quick recall: what does homogeneous mean?",
                      message: "Explain it in your own words, then give one statistics example.", more: 0, routine: false, actions: nil),
                .init(at: at(485), title: "Read the ONERA papers", message: "Priority: EGO (1998), constrained BO (2014).", more: 1, routine: false,
                      actions: [.init(id: "!act:done:paper", label: "Read")]),
                .init(at: at(1500), title: "Probability quiz, level 2", message: "Scenario to distribution.", more: 0, routine: false, actions: nil),
            ],
            mails: [
                .init(id: "1", receivedAt: at(-40), from: "dekanat.statistik@tu-dortmund.de",
                      subject: "Registration programming courses WS 26/27",
                      summary: "Register for SAS / Python courses via the survey by Sunday.",
                      category: "registration", deadline: day(6)),
                .init(id: "2", receivedAt: at(-120), from: "\"TU Dortmund\" <rundmail@tu-dortmund.de>",
                      subject: "New VPN access by 21 December",
                      summary: "Set up eduVPN before Ivanti shuts down.",
                      category: "deadline", deadline: day(14)),
                .init(id: "3", receivedAt: at(-3000), from: "\"Christian Wurtz (via Moodle)\" <noreply@tu-dortmund.de>",
                      subject: "First exam in Statistical Theory",
                      summary: "First exam on 13 February, 12:00-14:00, Audimax.",
                      category: "exam", deadline: nil),
            ],
            generatedAt: now
        )
    }
}
