import SwiftUI

struct AgendaView: View {
    let model: AppModel
    @State private var content: CGFloat = 90
    private let bar: CGFloat = 62        // room for the floating bar

    var body: some View {
        let height = min(max(content + bar, 130), model.prefs.showWorld ? 230 : 300)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 10).id("top")
                    if model.eventAccess != .granted { AccessCard(model: model, reminders: false).padding(.bottom, 12) }
                    selectedDay
                    ForEach(model.upcoming, id: \.day) { entry in
                        heading(dayName(entry.day), nil).padding(.top, 14)
                        ForEach(entry.items) { row($0) }
                    }
                }
                .padding(.horizontal, 10)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                    content = h        // PopoverView animates the total
                }
            }
            .safeAreaPadding(.bottom, bar)      // an opened row scrolls clear of the bar
            .scrollIndicators(.never)
            .onChange(of: model.expanded) { _, id in
                if let id { withAnimation(Motion.spring) { proxy.scrollTo(id) } }
            }
            .onChange(of: model.selected) { proxy.scrollTo("top", anchor: .top) }
        }
        .frame(height: height)
        .mask {
            // Rows fade before they slide under the bar.
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24)
                Color.clear.frame(height: 40)
            }
        }
    }

    @ViewBuilder private var selectedDay: some View {
        let split = model.splitSelected
        if model.eventAccess == .granted || !model.visibleItems.isEmpty { heading(dayName(model.selected), freeText) }
        let hasOverdue = model.isToday && !model.overdue.isEmpty
        if hasOverdue || split.earlier.count >= 2 {
            HStack(spacing: 8) {
                if split.earlier.count >= 2 { fold("\(split.earlier.count) earlier", open: model.showEarlier) { model.showEarlier.toggle() } }
                if hasOverdue { fold("\(model.overdue.count) overdue", open: model.showOverdue) { model.showOverdue.toggle() } }
            }
        }
        if hasOverdue, model.showOverdue { ForEach(model.overdue) { row($0) } }
        if model.showEarlier || split.earlier.count < 2 { ForEach(split.earlier) { row($0) } }
        // The now-line sits after everything that has already started.
        let started = split.rest.filter { $0.isAllDay || $0.start <= model.now }
        let ahead = split.rest.filter { !$0.isAllDay && $0.start > model.now }
        ForEach(started) { row($0) }
        if model.isToday, !ahead.isEmpty { NowLine(now: model.now) }
        ForEach(ahead) { row($0) }
        if split.earlier.isEmpty, split.rest.isEmpty, model.eventAccess == .granted {
            Text("Nothing scheduled").font(.system(size: 13)).foregroundStyle(.secondary).padding(.horizontal, 6).padding(.vertical, 6)
        }
    }

    private func row(_ item: AgendaItem) -> some View { AgendaRow(model: model, item: item).id(item.id) }

    private func heading(_ title: String, _ detail: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Spacer()
            if let detail { Text(detail).font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 6).padding(.bottom, 4)
        .accessibilityAddTraits(.isHeader)
    }

    private func fold(_ title: String, open: Bool, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.spring, action) } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0))
                Text(title).font(.system(size: 12)).monospacedDigit()
            }
            .foregroundStyle(.secondary).padding(.horizontal, 6).frame(height: 24).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(open ? "expanded" : "collapsed")
    }

    private func dayName(_ day: Date) -> String {
        let date = ClockFace.format(day, "EEEEdMMMM")
        if day == model.today { return "Today" }
        if day == model.cal.date(byAdding: .day, value: 1, to: model.today) { return "Tomorrow" }
        return date
    }

    /// One plain sentence about the gap you are in, only for today.
    private var freeText: String? {
        guard model.isToday, model.eventAccess == .granted else { return model.isToday ? nil : ClockFace.format(model.selected, "yyyy") == ClockFace.format(model.today, "yyyy") ? nil : ClockFace.format(model.selected, "yyyy") }
        let events = model.items(on: model.today).filter { $0.kind == .event && !$0.isAllDay }
        if events.contains(where: { $0.isRunning(at: model.now) }) { return nil }
        guard let next = events.first(where: { $0.start > model.now }) else { return events.isEmpty ? nil : "Free for the rest of the day" }
        return "Free for \(AgendaRow.duration(from: model.now, to: next.start))"
    }
}

struct NowLine: View {
    let now: Date
    var body: some View {
        HStack(spacing: 6) {
            Text(ClockFace.format(now, "jmm")).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.tint)
                .frame(width: AgendaRow.timeWidth, alignment: .leading)
            Capsule().fill(.tint).frame(height: 1.5)
        }
        .padding(.horizontal, 6).frame(height: 18)
        .accessibilityLabel("Now")
    }
}

struct AgendaRow: View {
    static let timeWidth: CGFloat = 46
    let model: AppModel
    let item: AgendaItem
    @State private var hovered = false

    var body: some View {
        let past = item.isPast(at: model.now)
        let open = model.expanded == item.id
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(item.isAllDay ? "All day" : ClockFace.format(item.start, "jmm"))
                    .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: Self.timeWidth, alignment: .leading)
                mark
                Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    .strikethrough(item.isCompleted).foregroundStyle(item.isCompleted ? .secondary : .primary)
                Spacer(minLength: 4)
                trailing(past: past)
            }
            .frame(height: 30)
            if open { detail(past: past).transition(.opacity) }
        }
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(open ? 0.07 : hovered ? 0.045 : 0)))
        .opacity(past ? 0.5 : 1)
        .contentShape(.rect)
        .onHover { hovered = $0 }
        .onTapGesture { model.toggle(item) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.title), \(timeRange)")
        .accessibilityAction { model.toggle(item) }
    }

    @ViewBuilder private var mark: some View {
        if item.kind == .reminder {
            Button { model.complete(item) } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13)).foregroundStyle(item.color.color).frame(width: 18, height: 24).contentShape(.rect)
            }
            .buttonStyle(.plain).help(item.isCompleted ? "Mark as not done" : "Mark as done")
            .accessibilityLabel(item.isCompleted ? "Mark as not done" : "Mark as done")
        } else {
            // Hollow while an invitation is unanswered.
            Capsule().fill(item.color.color.opacity(item.isTentative ? 0.25 : 1))
                .overlay { if item.isTentative { Capsule().strokeBorder(item.color.color, lineWidth: 1) } }
                .frame(width: item.isTentative ? 4 : 3, height: 16).frame(width: 18)
        }
    }

    @ViewBuilder private func trailing(past: Bool) -> some View {
        if let link = item.link, !past {
            if item.isJoinable(at: model.now) {
                Button { link.open(); model.dismiss() } label: {
                    Text("Join").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 3)
                }
                .buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.small).help("Join in \(link.service) (J)")
            } else {
                Button { link.open(); model.dismiss() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "video").font(.system(size: 10, weight: .medium))
                        if hovered { Text("Join").font(.system(size: 11, weight: .medium)) }
                    }
                    .padding(.horizontal, 7).frame(height: 20)
                    .background(Capsule().fill(.primary.opacity(hovered ? 0.1 : 0))).contentShape(.capsule)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help("Join in \(link.service)").accessibilityLabel("Join in \(link.service)")
            }
        } else if item.kind == .event, !item.isAllDay {
            Text(Self.duration(from: item.start, to: item.end)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.quiet)
        }
    }

    private func detail(past: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(timeRange).monospacedDigit()
            if let place = item.location, !place.isEmpty, MeetingLink.find(in: [place]) == nil { Text(place).lineLimit(2) }
            if let notes = item.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty, item.link == nil { Text(notes).lineLimit(3) }
            HStack(spacing: 12) {
                Button(item.kind == .reminder ? "Open in Reminders" : "Open in Calendar") { model.openInCalendar(item) }
                if let link = item.link {
                    Button("Copy \(link.service) link") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
                    }
                }
            }
            .buttonStyle(.plain).foregroundStyle(.primary).fontWeight(.medium).padding(.top, 1)
        }
        .font(.system(size: 11.5)).foregroundStyle(.secondary)
        .padding(.leading, Self.timeWidth + 30).padding(.bottom, 9)
    }

    private var timeRange: String {
        if item.isAllDay { return "All day · \(item.calendarName)" }
        if item.kind == .reminder { return "\(ClockFace.format(item.start, "jmm")) · \(item.calendarName)" }
        return "\(ClockFace.format(item.start, "jmm")) – \(ClockFace.format(item.end, "jmm")) · \(item.calendarName)"
    }

    static func duration(from a: Date, to b: Date) -> String {
        let m = max(0, Int((b.timeIntervalSince(a) / 60).rounded(.up)))
        return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }
}

/// Shown in place of the agenda until calendar access exists. The rest of the popover works without it.
struct AccessCard: View {
    let model: AppModel
    let reminders: Bool

    var body: some View {
        let denied = model.eventAccess == .denied
        VStack(alignment: .leading, spacing: 8) {
            Text(denied ? "Calendar access is off" : "See your day here").font(.system(size: 13, weight: .semibold))
            Text(denied ? "Turn on full access for Noonday in System Settings." : "Works with every account in Apple Calendar. Nothing leaves your Mac.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(denied ? "Open System Settings" : "Connect Calendar") {
                if denied { model.openPrivacySettings(reminders: false) } else { model.connect(reminders: false) }
            }
            .buttonStyle(.glassProminent).buttonBorderShape(.capsule).padding(.top, 2)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
