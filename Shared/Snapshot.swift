import Foundation

/// What the widgets show, same shape as GET /v1/widget. Mock data for now.
struct Snapshot {
    struct Reminder: Identifiable {
        let id = UUID()
        let at: Date
        let title: String
        /// Later times of the same schedule (e.g. medication every 30 min)
        let more: Int
    }

    struct Mail: Identifiable {
        let id = UUID()
        let receivedAt: Date
        let from: String
        let subject: String
        let summary: String
        let deadline: String?
    }

    var mailsToday: Int
    var reminders: [Reminder]
    var mails: [Mail]
    var generatedAt: Date

    static func mock(now: Date = .now) -> Snapshot {
        let at = { (minutes: Double) in now.addingTimeInterval(minutes * 60) }
        return Snapshot(
            mailsToday: 2,
            reminders: [
                .init(at: at(5), title: "Check the smoke sensor", more: 9),
                .init(at: at(25), title: "Take your medication", more: 13),
                .init(at: at(260), title: "Quick recall: what does homogeneous mean?", more: 0),
                .init(at: at(485), title: "Read the ONERA papers for the lab application", more: 1),
                .init(at: at(600), title: "Probability quiz, level 2", more: 0),
            ],
            mails: [
                .init(receivedAt: at(-40), from: "Dekanat Statistik",
                      subject: "Registration programming courses WS 26/27",
                      summary: "Register for SAS / Python courses via the survey by Sunday, 13 December.",
                      deadline: "2026-12-13"),
                .init(receivedAt: at(-120), from: "TU Dortmund",
                      subject: "New VPN access by 21 December",
                      summary: "Set up eduVPN before Ivanti shuts down on 21 December.",
                      deadline: "2026-12-21"),
                .init(receivedAt: at(-3000), from: "Statistical Theory (Moodle)",
                      subject: "First exam in Statistical Theory",
                      summary: "First exam on 13 February 2027, 12:00-14:00, Audimax.",
                      deadline: "2027-02-13"),
            ],
            generatedAt: now
        )
    }
}
