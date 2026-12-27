import SwiftUI

/// Text greys below .secondary. The system's tertiary and quaternary are too faint to read at these sizes.
extension ShapeStyle where Self == Color {
    static var quiet: Color { .primary.opacity(0.5) }
    static var faint: Color { .primary.opacity(0.3) }
}

struct PopoverView: View {
    @Bindable var model: AppModel
    let resize: (CGFloat) -> Void
    @State private var height: CGFloat = 480

    var body: some View {
        VStack(spacing: 0) {
            CalendarHeader(model: model).padding(.horizontal, 16).padding(.top, 14)
            ZStack(alignment: .top) {
                if model.pickingMonth { MonthPicker(model: model).transition(.opacity) }
                else { MonthView(model: model).transition(.opacity) }
            }
            .frame(height: MonthView.height, alignment: .top)
            .padding(.horizontal, 12).padding(.top, 8)
            .onContinuousHover { phase in
                if case .active = phase { model.overGrid = true } else { model.overGrid = false }
            }
            Divider().opacity(0.6).padding(.horizontal, 16).padding(.top, 8)
            if model.prefs.showWorld {
                WorldClocks(model: model).padding(.horizontal, 16).padding(.top, 10)
                    .transition(.opacity)
                Divider().opacity(0.6).padding(.horizontal, 16).padding(.top, 10)
            }
            if let version = model.updater.available {
                HStack {
                    Text("Noonday \(version) is ready").foregroundStyle(.secondary)
                    Spacer()
                    Button("Update…", action: model.updater.check).buttonStyle(.link)
                }
                .font(.system(size: 12)).padding(.horizontal, 16).padding(.top, 10)
            }
            AgendaView(model: model)
        }
        .frame(width: PanelController.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
            withAnimation(model.isOpen ? Motion.spring : nil) { height = h }
        }
        .modifier(AnimatedHeight(height: height, changed: resize))
        .overlay(alignment: .bottom) { BottomBar(model: model).padding(10) }
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            // Mostly solid, so a bright window behind never washes out the text.
            RoundedRectangle(cornerRadius: 18).fill(Color(nsColor: .windowBackgroundColor).opacity(0.72))
            RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .ignoresSafeArea()
    }
}

/// Reports the height on every frame of a spring, so the window can follow it. A new change picks up mid-flight.
private struct AnimatedHeight: ViewModifier, Animatable {
    var height: CGFloat
    let changed: (CGFloat) -> Void
    nonisolated var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }
    func body(content: Content) -> some View {
        content.frame(height: height, alignment: .top)
            .onChange(of: height, initial: true) { _, h in changed(h) }
    }
}

/// Month name and the one glass control at the top: back, today, forward.
struct CalendarHeader: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            Button { model.toggleMonthPicker() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(ClockFace.format(model.month, "LLLL")).font(.system(size: 20, weight: .semibold))
                    Text(ClockFace.format(model.month, "yyyy")).font(.system(size: 20)).foregroundStyle(.secondary).monospacedDigit()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Choose a month (M)")
            .accessibilityHint("Opens the month picker")
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                key("chevron.left", "Previous month (⌘←)") { model.move(months: -1) }
                key("circle.fill", "Today (T)", size: 6) { model.goToday() }
                    .opacity(model.isToday && !model.pickingMonth ? 0.35 : 1)
                key("chevron.right", "Next month (⌘→)") { model.move(months: 1) }
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .frame(height: 28)
    }

    private func key(_ symbol: String, _ help: String, size: CGFloat = 11, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).frame(width: 30, height: 26).contentShape(.rect)
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
}
