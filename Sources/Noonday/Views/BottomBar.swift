import SwiftUI

/// Floating glass over the agenda: quick add, world clocks, settings.
struct BottomBar: View {
    @Bindable var model: AppModel

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    if let draft = model.draft { preview(draft).transition(.opacity) }
                    field.frame(height: 34)
                }
                .padding(.horizontal, 12)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 17))
                if model.draft == nil {
                    HStack(spacing: 0) {
                        icon("globe", "World clocks (W)", on: model.prefs.showWorld) { withAnimation(Motion.spring) { model.prefs.showWorld.toggle() } }
                        icon("gearshape", "Settings (⌘,)", on: false) { model.openSettings() }
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
        }
    }

    @ViewBuilder private var field: some View {
        if let notice = model.notice, model.quickText.isEmpty {
            HStack {
                Text(notice.text).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 4)
                if notice.undo != nil {
                    Button("Undo") { model.undo() }.buttonStyle(.plain).font(.system(size: 13, weight: .semibold)).help("Undo (⌘Z)")
                }
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 7) {
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
                // The field exists only while it is in use. Otherwise it takes focus when the popover opens, and the
                // arrow keys and N stop working.
                if model.quickFocused {
                    QuickField(text: $model.quickText, submit: model.submitQuick, blur: { model.quickFocused = false })
                } else {
                    Button { model.quickFocused = true } label: {
                        Text(model.quickText.isEmpty ? "New event or reminder" : model.quickText).font(.system(size: 13)).lineLimit(1)
                            .foregroundStyle(model.quickText.isEmpty ? .secondary : .primary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(.plain).help("New event or reminder (N)")
                }
                if model.draft != nil {
                    Button { model.submitQuick() } label: { Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold)) }
                        .buttonStyle(.glassProminent).buttonBorderShape(.circle).controlSize(.small).help("Add (Return)").accessibilityLabel("Add")
                }
            }
        }
    }

    /// What Return will create, in words, so a misread date is caught before it is saved.
    private func preview(_ d: QuickAddDraft) -> some View {
        let isReminder = model.quickIsReminderNow
        let day = d.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let time = d.isAllDay ? (isReminder ? "" : ", all day")
            : ", " + ClockFace.format(d.start, "jmm") + (isReminder ? "" : " – " + ClockFace.format(d.end, "jmm"))
        return VStack(alignment: .leading, spacing: 3) {
            Text(d.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(day + time + (d.repeats.map { ", \($0.label)" } ?? "") + (d.location.map { " · \($0)" } ?? "")).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 10) {
                Picker("Kind", selection: Binding(get: { isReminder }, set: { model.quickIsReminder = $0 })) {
                    Text("Event").tag(false)
                    Text("Reminder").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small).help("Switch (⌘R)")
                Spacer(minLength: 0)
                Menu {
                    ForEach(model.writable) { c in
                        Button("\(c.title) (\(c.account))") { if isReminder { model.prefs.reminderList = c.id } else { model.prefs.eventCalendar = c.id } }
                    }
                } label: {
                    Text(model.quickTarget?.title ?? "Default").font(.system(size: 12)).lineLimit(1)
                }
                .menuStyle(.button).buttonStyle(.plain).foregroundStyle(.secondary).fixedSize()
                .help(isReminder ? "List for new reminders" : "Calendar for new events")
            }
            .padding(.top, 5)
        }
        .padding(.top, 12).padding(.bottom, 4)
    }

    private func icon(_ name: String, _ help: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 13, weight: .medium)).foregroundStyle(on ? .primary : .secondary)
                .frame(width: 34, height: 34).contentShape(.rect)
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}

/// A text field that has the keyboard as soon as it is on screen. SwiftUI's focus state asks for it later, and sometimes loses.
private struct QuickField: NSViewRepresentable {
    @Binding var text: String
    let submit: () -> Void
    let blur: () -> Void

    final class Field: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
            currentEditor()?.moveToEndOfDocument(nil)      // text left from before is continued, not replaced
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: QuickField
        init(_ p: QuickField) { parent = p }
        func controlTextDidChange(_ n: Notification) { if let f = n.object as? NSTextField { parent.text = f.stringValue } }
        func controlTextDidEndEditing(_ n: Notification) { parent.blur() }
        func control(_ c: NSControl, textView: NSTextView, doCommandBy s: Selector) -> Bool {
            guard s == #selector(NSResponder.insertNewline) else { return false }
            parent.submit()
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> Field {
        let f = Field()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: 13)
        f.placeholderString = "Lunch tomorrow 1pm"
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.stringValue = text
        f.delegate = context.coordinator
        f.setAccessibilityLabel("New event or reminder")
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }
    func updateNSView(_ f: Field, context: Context) {
        context.coordinator.parent = self
        if f.stringValue != text { f.stringValue = text }
    }
}
