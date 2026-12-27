import SwiftUI

struct MonthView: View {
    static let row: CGFloat = 34
    static let height: CGFloat = 18 + 4 + row * 6
    let model: AppModel
    @Namespace private var selection

    var body: some View {
        let cal = model.cal
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                if model.prefs.showWeekNumbers { Color.clear.frame(width: 22, height: 1) }
                ForEach(Array(MonthGrid.weekdaySymbols(cal).enumerated()), id: \.offset) { _, s in
                    Text(s).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.quiet).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 18)
            .accessibilityHidden(true)
            ZStack {
                grid(cal)
                    .id(model.month)
                    // The old month leaves at once; two months of digits on top of each other can't be read.
                    .transition(.asymmetric(insertion: .offset(x: 22 * model.direction).combined(with: .opacity), removal: .identity))
            }
            .frame(height: Self.row * 6)
            .clipped()
        }
    }

    private func grid(_ cal: Calendar) -> some View {
        let days = MonthGrid.days(of: model.month, cal)
        return VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { w in
                let row = days[(w * 7)..<(w * 7 + 7)]
                HStack(spacing: 0) {
                    if model.prefs.showWeekNumbers {
                        Text(String(MonthGrid.isoWeek(ofRow: row, cal)))
                            .font(.system(size: 9.5)).monospacedDigit().foregroundStyle(.quiet).frame(width: 22)
                            .accessibilityHidden(true)
                    }
                    ForEach(row, id: \.self) { cell($0, cal) }
                }
                .frame(height: Self.row)
            }
        }
    }

    private func cell(_ day: Date, _ cal: Calendar) -> some View {
        let inMonth = cal.isDate(day, equalTo: model.month, toGranularity: .month)
        let isToday = day == model.today, isSelected = day == model.selected
        let count = model.items(on: day).count
        return Button { model.select(day) } label: {
            ZStack {
                if isToday { Circle().fill(.primary).frame(width: 28, height: 28) }
                if isSelected {
                    Circle().strokeBorder(.primary.opacity(isToday ? 0.35 : 0), lineWidth: 1.5)
                        .background(Circle().fill(.primary.opacity(isToday ? 0 : 0.11)))
                        .frame(width: isToday ? 34 : 30, height: isToday ? 34 : 30)
                        .matchedGeometryEffect(id: "selection", in: selection)
                }
                Text(String(cal.component(.day, from: day)))
                    .font(.system(size: 13, weight: isToday ? .bold : .medium)).monospacedDigit().offset(y: -1.5)
                    .foregroundStyle(isToday ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor))
                        : !inMonth ? AnyShapeStyle(.faint)
                        : cal.isDateInWeekend(day) ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                // The busy line: wider means more on that day.
                Capsule()
                    .fill(isToday ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(0.65)) : AnyShapeStyle(.primary.opacity(inMonth ? 0.42 : 0.16)))
                    .frame(width: count == 0 ? 0 : min(CGFloat(count) * 4 - 1, 15), height: 2)
                    .offset(y: 9.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))\(isToday ? ", today" : ""), \(count) \(count == 1 ? "item" : "items")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct MonthPicker: View {
    let model: AppModel

    var body: some View {
        let cal = model.cal
        let year = cal.component(.year, from: model.pickedMonth)
        VStack(spacing: 10) {
            HStack {
                Button { model.shiftPicked(-12) } label: { Image(systemName: "chevron.left").frame(width: 28, height: 24).contentShape(.rect) }
                    .help("Previous year (Page Up)").accessibilityLabel("Previous year")
                Text(String(year)).font(.system(size: 14, weight: .semibold)).monospacedDigit().frame(width: 60)
                Button { model.shiftPicked(12) } label: { Image(systemName: "chevron.right").frame(width: 28, height: 24).contentShape(.rect) }
                    .help("Next year (Page Down)").accessibilityLabel("Next year")
            }
            .buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(1...12, id: \.self) { m in
                    let date = cal.date(from: DateComponents(year: year, month: m)) ?? model.month
                    let isNow = cal.isDate(date, equalTo: model.today, toGranularity: .month)
                    let picked = date == model.pickedMonth
                    Button { model.pick(month: date) } label: {
                        Text(ClockFace.format(date, "LLL"))
                            .font(.system(size: 13, weight: isNow ? .bold : .medium))
                            .frame(maxWidth: .infinity).frame(height: 38)
                            .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(picked ? 0.11 : 0)))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
            }
        }
        .padding(.top, 4)
    }
}
