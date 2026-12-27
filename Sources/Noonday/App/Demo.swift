import AppKit

/// `Noonday --demo busy|empty|denied|ask|stress [--dark|--light] [--at 2026-12-27T14:46] [--keys "right,right,n"] [--type text]
///  [--theme swiss] [--settings 0|1|2] [--click] [--trace] [--selftest] [--bench] [--sheet out.png] [--update 1.2.0] [--second-zone]`
/// Runs on fixtures with its own preferences. It never reads your calendars or changes your settings.
@MainActor struct Demo {
    let args: [String]
    let source: DemoSource
    let clock: () -> Date
    let defaults: UserDefaults

    static func fromArguments() -> Demo? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--demo") else { return nil }
        let mode = DemoSource.Mode(rawValue: args.dropFirst(i + 1).first ?? "") ?? .busy
        var offset = 0.0
        if let at = value("--at", args) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd'T'HH:mm"
            offset = f.date(from: at).map { $0.timeIntervalSinceNow } ?? 0
        }
        let clock = { Date().addingTimeInterval(offset) }
        let suite = "io.github.mateuszhoffman.noonday.demo"
        UserDefaults().removePersistentDomain(forName: suite)
        let d = UserDefaults(suiteName: suite)!
        d.set(value("--theme", args), forKey: "theme")
        d.set(args.contains("--seconds"), forKey: "showSeconds")
        d.set(args.contains("--weeks"), forKey: "showWeekNumbers")
        d.set(args.contains("--world"), forKey: "showWorld")
        if args.contains("--second-zone") { d.set("TokyoAsia/Tokyo", forKey: "menuBarCity") }
        let cities = [City(name: "San Francisco", zone: "America/Los_Angeles"), City(name: "London", zone: "Europe/London"), City(name: "Tokyo", zone: "Asia/Tokyo")]
        d.set(try? JSONEncoder().encode(cities), forKey: "cities")
        return Demo(args: args, source: DemoSource(mode: mode, now: clock()), clock: clock, defaults: d)
    }

    private static func value(_ flag: String, _ args: [String]) -> String? {
        args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }

    func run(model: AppModel, panel: PanelController, status: StatusItemController, settings: SettingsWindow) {
        if args.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if args.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
        if let out = Self.value("--sheet", args) { Self.sheet(to: out, date: clock()); exit(0) }
        if args.contains("--click") { click(panel, status); return }
        model.updater.available = Self.value("--update", args)
        if args.contains("--closed") { return }
        panel.staysOpen = true
        if let tab = Self.value("--settings", args) { settings.show(); settings.select(tab: Int(tab) ?? 0); return }
        if args.contains("--trace") {
            let t = Date()
            panel.onResize = { print(String(format: "%.0f ms: height %.0f", Date().timeIntervalSince(t) * 1000, $0)); fflush(stdout) }
        }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if args.contains("--bench") { await bench(panel); exit(0) }
            if args.contains("--selftest") { await selfTest(model, panel, status) }
            panel.open()
            try? await Task.sleep(for: .milliseconds(300))
            for k in (Self.value("--keys", args) ?? "").split(separator: ",") { press(String(k), panel); try? await Task.sleep(for: .milliseconds(120)) }
            if args.contains("--trace") {
                try? await Task.sleep(for: .milliseconds(300))
                print("keyboard: \(panel.panel.firstResponder is NSText ? "quick add" : "grid"), key=\(panel.panel.isKeyWindow), asked=\(model.quickFocused)"); fflush(stdout)
            }
            if let scrub = Self.value("--scrub", args).flatMap(Double.init) { model.scrub = scrub }
            if let text = Self.value("--type", args) { model.quickText = text; model.quickFocused = true }
        }
    }

    /// Sends real key events through the panel, so demo runs exercise the same path as your keyboard.
    private func press(_ name: String, _ panel: PanelController) {
        let codes: [String: UInt16] = ["left": 123, "right": 124, "down": 125, "up": 126, "enter": 36, "tab": 48, "esc": 53]
        let plain = name.replacingOccurrences(of: "cmd+", with: "")
        guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: name.hasPrefix("cmd+") ? .command : [],
                                       timestamp: 0, windowNumber: panel.panel.windowNumber, context: nil, characters: plain,
                                       charactersIgnoringModifiers: plain, isARepeat: false, keyCode: codes[plain] ?? 0) else { return }
        panel.panel.sendEvent(e)
    }

    /// Uses the real app with real key events, twice over, and exits with 1 if anything is off. check.sh runs it.
    private func selfTest(_ model: AppModel, _ panel: PanelController, _ status: StatusItemController) async {
        var failures = 0
        func check(_ what: String, _ ok: Bool) { if !ok { failures += 1; print("FAILED: \(what)") } }
        func settle() async { try? await Task.sleep(for: .milliseconds(250)) }
        var typing: Bool { panel.panel.firstResponder is NSText }
        for round in 1...2 {
            status.clickItem()
            await settle()
            check("round \(round): a click on the menu bar item opens the popover", panel.isOpen)
            check("round \(round): the grid has the keyboard after opening", !typing)
            let start = model.selected
            press("right", panel)
            check("round \(round): the right arrow moves a day", model.selected == model.cal.date(byAdding: .day, value: 1, to: start))
            press("n", panel)
            await settle()
            check("round \(round): N puts the keyboard in quick add", typing)
            // The popover has the real keyboard while this runs, so your own typing can land in it.
            if !model.quickText.isEmpty { print("selftest: \(model.quickText.count) characters were typed by someone else; run it again hands-off"); exit(2) }
            if let editor = panel.panel.firstResponder as? NSTextView {
                editor.string = "abc"
                editor.setSelectedRange(NSRange(location: 3, length: 0))
                if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.panel.windowNumber, context: nil,
                                            characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0) { NSApp.sendEvent(e) }
                check("round \(round): ⌘A selects the text in quick add", editor.selectedRange().length == 3)
                editor.string = ""
            }
            press("esc", panel)
            await settle()
            check("round \(round): Esc leaves quick add and keeps the popover", panel.isOpen && !typing)
            press("down", panel)
            check("round \(round): the down arrow works after quick add", model.selected == model.cal.date(byAdding: .day, value: 8, to: start))
            press("esc", panel)
            await settle()
            check("round \(round): Esc closes the popover", !panel.isOpen)
        }
        print(failures == 0 ? "selftest: passed" : "selftest: \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }

    /// Clicks the real menu bar item three times and prints what the popover did.
    private func click(_ panel: PanelController, _ status: StatusItemController) {
        Task {
            for n in 1...3 {
                try? await Task.sleep(for: .milliseconds(700))
                status.clickItem()
                try? await Task.sleep(for: .milliseconds(500))
                print("click \(n): open=\(panel.isOpen) key=\(panel.panel.isKeyWindow)")
            }
            exit(0)
        }
    }

    /// Time from the open call until the first frame is committed, over 20 opens.
    private func bench(_ panel: PanelController) async {
        var ms: [Double] = []
        for _ in 0..<20 {
            let t = ContinuousClock.now
            panel.open()
            CATransaction.flush()
            ms.append(Double((ContinuousClock.now - t).components.attoseconds) / 1e15)
            try? await Task.sleep(for: .milliseconds(120))
            panel.close()
            try? await Task.sleep(for: .milliseconds(60))
        }
        let s = ms.sorted()
        print(String(format: "open: first %.1f ms, median %.1f ms, worst %.1f ms", ms[0], s[10], s[19]))
    }

    /// Every theme on light, dark and tinted bars, for a look at all of them at once.
    private static func sheet(to path: String, date: Date) {
        let bars: [(NSColor, NSColor)] = [(NSColor(white: 0.95, alpha: 1), .black), (NSColor(white: 0.12, alpha: 1), .white), (NSColor(red: 0.2, green: 0.35, blue: 0.42, alpha: 1), .white)]
        let size = NSSize(width: 960, height: CGFloat(MenuBarTheme.allCases.count) * 34)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (row, theme) in MenuBarTheme.allCases.enumerated() {
            for (col, bar) in bars.enumerated() {
                let cell = NSRect(x: CGFloat(col) * 320, y: size.height - CGFloat(row + 1) * 34, width: 320, height: 34)
                bar.0.setFill(); cell.fill()
                let image = MenuBarRenderer.image(theme, ClockFace(date: date, seconds: col == 1, next: col == 2 ? "Design review in 6m" : nil))
                let tinted = NSImage(size: image.size, flipped: false) { r in image.draw(in: r); bar.1.set(); r.fill(using: .sourceIn); return true }
                tinted.draw(in: NSRect(x: cell.minX + 20, y: cell.minY + 6, width: image.size.width, height: image.size.height))
            }
        }
        NSGraphicsContext.current?.flushGraphics()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
