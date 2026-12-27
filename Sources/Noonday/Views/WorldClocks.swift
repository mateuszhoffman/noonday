import SwiftUI

struct WorldClocks: View {
    @Bindable var model: AppModel
    @State private var adding = false
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let time = model.now.addingTimeInterval(model.scrub * 60)
        VStack(spacing: 6) {
            ForEach(model.prefs.cities) { CityRow(model: model, city: $0, time: time) }
            if adding { search }
            else {
                HStack(spacing: 10) {
                    if !model.prefs.cities.isEmpty {
                        Slider(value: Binding(get: { model.scrub }, set: { model.scrub = ($0 / 15).rounded() * 15 }), in: -720...720)
                            .controlSize(.mini).tint(.primary.opacity(0.18)).accessibilityLabel("Preview another time")
                        Button { withAnimation(Motion.spring) { model.scrub = 0 } } label: {
                            Text(model.scrub == 0 ? "Now" : ClockFace.format(time, "jmm")).monospacedDigit().frame(width: 58, alignment: .trailing)
                        }
                        .foregroundStyle(model.scrub == 0 ? .secondary : .primary)
                        .help("Your time. Click to return to now")
                    }
                    Button { adding = true; focused = true } label: {
                        HStack(spacing: 4) { Image(systemName: "plus"); if model.prefs.cities.isEmpty { Text("Add a city") } }.contentShape(.rect)
                    }
                    .foregroundStyle(.secondary).help("Add a city").accessibilityLabel("Add a city")
                    if model.prefs.cities.isEmpty { Spacer() }
                }
                .buttonStyle(.plain).font(.system(size: 11.5, weight: .medium)).frame(height: 20)
            }
        }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField("City", text: $query, prompt: Text("City or time zone")).textFieldStyle(.plain).font(.system(size: 13)).focused($focused)
                .onSubmit { if let c = CitySearch.find(query).first { add(c) } }
                .onAppear { focused = true }
                .onChange(of: focused) { _, f in if !f { adding = false; query = "" } }
                .frame(height: 22)
            ForEach(CitySearch.find(query)) { c in
                Button { add(c) } label: {
                    HStack { Text(c.name); Spacer(); Text(ClockFace.format(model.now, "jmm", zone: c.timeZone)).monospacedDigit().foregroundStyle(.secondary) }
                        .font(.system(size: 12.5)).frame(height: 22).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func add(_ c: City) {
        withAnimation(Motion.spring) { if !model.prefs.cities.contains(c) { model.prefs.cities.append(c) }; adding = false }
        query = ""
    }
}

private struct CityRow: View {
    let model: AppModel
    let city: City
    let time: Date
    @State private var hovered = false

    var body: some View {
        var there = Calendar.current
        there.timeZone = city.timeZone
        let hour = there.component(.hour, from: time)
        let minutes = (city.timeZone.secondsFromGMT(for: time) - TimeZone.current.secondsFromGMT(for: time)) / 60
        return HStack(spacing: 7) {
            Image(systemName: (7..<19).contains(hour) ? "sun.max" : "moon").font(.system(size: 10.5)).foregroundStyle(.quiet).frame(width: 14)
                .accessibilityLabel((7..<19).contains(hour) ? "Day" : "Night")
            Text(city.name).font(.system(size: 13)).lineLimit(1)
            Text(offset(minutes, there)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.quiet)
            Spacer()
            if hovered {
                Button(action: remove) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18).contentShape(.rect)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Remove \(city.name)").accessibilityLabel("Remove \(city.name)")
            }
            Text(ClockFace.format(time, "jmm", zone: city.timeZone)).font(.system(size: 13, weight: .medium)).monospacedDigit()
        }
        .frame(height: 20).contentShape(.rect).onHover { hovered = $0 }
        .contextMenu { Button("Remove \(city.name)", action: remove) }
        .accessibilityElement(children: .combine).accessibilityAction(named: "Remove", remove)
    }

    private func remove() { withAnimation(Motion.spring) { model.prefs.cities.removeAll { $0 == city } } }

    /// "+9h, tomorrow". The day is only named when it differs from yours.
    private func offset(_ m: Int, _ there: Calendar) -> String {
        let sign = m < 0 ? "−" : "+", a = abs(m)
        let hours = m == 0 ? "same time" : a % 60 == 0 ? "\(sign)\(a / 60)h" : "\(sign)\(a / 60):\(String(format: "%02d", a % 60))"
        let d1 = Calendar.current.component(.day, from: time), d2 = there.component(.day, from: time)
        return d1 == d2 ? hours : hours + (m > 0 ? ", next day" : ", day before")
    }
}

enum CitySearch {
    /// Cities people look for that the time zone database files under another name.
    private static let extra: [String: String] = [
        "San Francisco": "America/Los_Angeles", "Seattle": "America/Los_Angeles", "San Diego": "America/Los_Angeles", "Las Vegas": "America/Los_Angeles",
        "Austin": "America/Chicago", "Dallas": "America/Chicago", "Houston": "America/Chicago", "Boston": "America/New_York", "Miami": "America/New_York",
        "Atlanta": "America/New_York", "Washington DC": "America/New_York", "Raleigh": "America/New_York", "Montreal": "America/Toronto", "Rio de Janeiro": "America/Sao_Paulo",
        "Kraków": "Europe/Warsaw", "Gdańsk": "Europe/Warsaw", "Wrocław": "Europe/Warsaw", "Munich": "Europe/Berlin", "Hamburg": "Europe/Berlin", "Frankfurt": "Europe/Berlin",
        "Barcelona": "Europe/Madrid", "Milan": "Europe/Rome", "Geneva": "Europe/Zurich", "Edinburgh": "Europe/London", "Manchester": "Europe/London", "Gothenburg": "Europe/Stockholm",
        "Bangalore": "Asia/Kolkata", "Bengaluru": "Asia/Kolkata", "Mumbai": "Asia/Kolkata", "Delhi": "Asia/Kolkata", "Chennai": "Asia/Kolkata", "Hyderabad": "Asia/Kolkata",
        "Beijing": "Asia/Shanghai", "Shenzhen": "Asia/Shanghai", "Osaka": "Asia/Tokyo", "Abu Dhabi": "Asia/Dubai", "Tel Aviv": "Asia/Jerusalem", "Hanoi": "Asia/Ho_Chi_Minh",
        "Cape Town": "Africa/Johannesburg", "Canberra": "Australia/Sydney", "Wellington": "Pacific/Auckland",
    ]
    private static let all: [City] = (TimeZone.knownTimeZoneIdentifiers.compactMap { id in
        id.contains("/") ? City(name: id.split(separator: "/").last!.replacingOccurrences(of: "_", with: " "), zone: id) : nil
    } + extra.map { City(name: $0.key, zone: $0.value) } + [City(name: "UTC", zone: "UTC")]).sorted { $0.name < $1.name }

    static func find(_ q: String) -> [City] {
        let fold: (String) -> String = { $0.replacingOccurrences(of: "ł", with: "l").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let q = fold(q.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return [] }
        let starts = all.filter { fold($0.name).hasPrefix(q) }
        return Array((starts + all.filter { !fold($0.name).hasPrefix(q) && fold($0.name + " " + $0.zone).contains(q) }).prefix(4))
    }
}
