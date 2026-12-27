import Foundation
import Observation

struct City: Codable, Equatable, Identifiable, Hashable, Sendable {
    var name: String
    var zone: String
    var id: String { name + zone }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }
}

extension Calendar {
    /// The grid, quick add and reminder dates count in the Gregorian calendar, also when the Mac is set to another one.
    /// Time zone, language and first day of the week stay the user's.
    static var gregorianHere: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        c.locale = .autoupdatingCurrent
        c.firstWeekday = Calendar.autoupdatingCurrent.firstWeekday
        return c
    }
}

enum Countdown: String, CaseIterable, Identifiable {
    case off, calls, all
    var id: String { rawValue }
    var label: String { switch self { case .off: "Never"; case .calls: "Calls"; case .all: "All events" } }
}

/// Everything the user can choose. Each property writes itself to defaults.
@MainActor @Observable final class Preferences {
    @ObservationIgnored private let d: UserDefaults
    var store: UserDefaults { d }
    var theme: MenuBarTheme { didSet { d.set(theme.rawValue, forKey: "theme") } }
    var hideAppleClock: Bool { didSet { d.set(hideAppleClock, forKey: "hideAppleClock") } }
    var showSeconds: Bool { didSet { d.set(showSeconds, forKey: "showSeconds") } }
    var countdown: Countdown { didSet { d.set(countdown.rawValue, forKey: "countdown") } }
    /// 0 follows the system, otherwise a Calendar weekday (1 Sunday, 2 Monday, 7 Saturday).
    var firstWeekday: Int { didSet { d.set(firstWeekday, forKey: "firstWeekday") } }
    var showWeekNumbers: Bool { didSet { d.set(showWeekNumbers, forKey: "showWeekNumbers") } }
    var showWorld: Bool { didSet { d.set(showWorld, forKey: "showWorld") } }
    var hiddenCalendars: Set<String> { didSet { d.set(Array(hiddenCalendars), forKey: "hiddenCalendars") } }
    /// The city whose time is also in the menu bar.
    var menuBarCity: String? { didSet { d.set(menuBarCity, forKey: "menuBarCity") } }
    var cities: [City] { didSet { d.set(try? JSONEncoder().encode(cities), forKey: "cities") } }
    var eventCalendar: String? { didSet { d.set(eventCalendar, forKey: "eventCalendar") } }
    var reminderList: String? { didSet { d.set(reminderList, forKey: "reminderList") } }
    var hotKey: HotKeyCombo? { didSet { d.set(try? JSONEncoder().encode(hotKey), forKey: "hotKey") } }

    init(defaults: UserDefaults) {
        d = defaults
        theme = MenuBarTheme(rawValue: d.string(forKey: "theme") ?? "") ?? .refined
        // On from the first start, unless that would take another app's icon away too. Then it is the user's call.
        let hide = d.object(forKey: "hideAppleClock") as? Bool ?? AppleClock.appsLosingIcons().isEmpty
        hideAppleClock = hide
        d.set(hide, forKey: "hideAppleClock")
        showSeconds = d.bool(forKey: "showSeconds")
        countdown = Countdown(rawValue: d.string(forKey: "countdown") ?? "") ?? .calls
        firstWeekday = d.integer(forKey: "firstWeekday")
        showWeekNumbers = d.bool(forKey: "showWeekNumbers")
        showWorld = d.bool(forKey: "showWorld")
        hiddenCalendars = Set(d.stringArray(forKey: "hiddenCalendars") ?? [])
        cities = d.data(forKey: "cities").flatMap { try? JSONDecoder().decode([City].self, from: $0) } ?? []
        menuBarCity = d.string(forKey: "menuBarCity")
        eventCalendar = d.string(forKey: "eventCalendar")
        reminderList = d.string(forKey: "reminderList")
        // An encoded nil means the user removed the shortcut; no data means first launch.
        if let data = d.data(forKey: "hotKey") { hotKey = try? JSONDecoder().decode(HotKeyCombo?.self, from: data) }
        else { hotKey = .standard }
    }

    var calendar: Calendar {
        var c = Calendar.gregorianHere
        if firstWeekday > 0 { c.firstWeekday = firstWeekday }
        return c
    }
}
