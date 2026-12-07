import Foundation

/// What the widget shows. Mock data for now; later filled from the ziron API.
struct Snapshot {
    struct Reminder: Identifiable {
        let id = UUID()
        let time: Date
        let title: String
    }

    var servicesUp: Int
    var servicesDown: [String]
    var servicesPaused: Int
    var reminders: [Reminder]
    var updatedAt: Date

    var allUp: Bool { servicesDown.isEmpty }
    var total: Int { servicesUp + servicesDown.count }

    static func mock(now: Date = .now) -> Snapshot {
        let at = { (minutes: Double) in now.addingTimeInterval(minutes * 60) }
        return Snapshot(
            servicesUp: 9,
            servicesDown: ["nocrop API"],
            servicesPaused: 4,
            reminders: [
                .init(time: at(25), title: "Take medicine"),
                .init(time: at(70), title: "Check smoke sensor"),
                .init(time: at(190), title: "Read ONERA paper"),
                .init(time: at(300), title: "Probability quiz"),
                .init(time: at(600), title: "Check Dekanat mail"),
                .init(time: at(720), title: "Call mom"),
                .init(time: at(900), title: "Backup Mongo"),
                .init(time: at(1080), title: "Water the plants"),
                .init(time: at(1260), title: "Submit Analysis homework"),
                .init(time: at(1440), title: "Project team meeting"),
                .init(time: at(1620), title: "Renew domain"),
                .init(time: at(1800), title: "Groceries"),
            ],
            updatedAt: now
        )
    }
}
