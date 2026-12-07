import Foundation

/// What the widget shows, same shape as GET /v1/widget. Mock data for now.
struct Snapshot {
    struct Reminder: Identifiable {
        let id = UUID()
        let at: Date
        let title: String
    }

    struct Mail: Identifiable {
        let id = UUID()
        let receivedAt: Date
        let from: String
        let subject: String
        let deadline: String?
    }

    var reminders: [Reminder]
    var mails: [Mail]
    var generatedAt: Date

    static func mock(now: Date = .now) -> Snapshot {
        let at = { (minutes: Double) in now.addingTimeInterval(minutes * 60) }
        return Snapshot(
            reminders: [
                .init(at: at(25), title: "Take medicine"),
                .init(at: at(70), title: "Check smoke sensor"),
                .init(at: at(190), title: "Read ONERA paper"),
                .init(at: at(300), title: "Probability quiz"),
                .init(at: at(600), title: "Check Dekanat mail"),
                .init(at: at(720), title: "Call mom"),
            ],
            mails: [
                .init(receivedAt: at(-90), from: "Examination Office", subject: "Exam registration closes Friday", deadline: "2026-12-11"),
                .init(receivedAt: at(-300), from: "Big Data (Moodle)", subject: "No lecture today", deadline: nil),
                .init(receivedAt: at(-1500), from: "Reading Courses", subject: "Welcome to the course room", deadline: nil),
            ],
            generatedAt: now
        )
    }
}
