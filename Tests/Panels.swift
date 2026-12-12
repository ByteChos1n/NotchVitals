import Cocoa

func runPanelTests() {
    precondition(PanelLayout.cell(3).midX == settingsRect.midX)
    precondition(PanelLayout.usage.midY == settingsRect.midY)
    precondition(!PanelLayout.usage.intersects(settingsRect))
    precondition(NSRect(origin:.zero,size:PanelLayout.size).contains(settingsRect))
    let saved = slots
    for choice in Mode.allCases {
        mode = choice
        configurePanels(notch:nil)
        let item = statusItem!
        let button = item.button!
        precondition(!strip.isVisible && visibleSlots == 0..<2 && button.image?.isTemplate == true)
        precondition(slots == (prefs.object(forKey:"slots") == nil ? [.cpu,.ram,.temp,.fan,.used,.network] : saved))
        if choice == .pinned { RunLoop.main.run(until:Date(timeIntervalSinceNow:0.3)) }
        button.performClick(nil)
        precondition(expanded && panelVisible && visibleSlots == 0..<6 && outsideClick != nil)
        precondition(NSScreen.screens.contains { $0.frame.contains(pop!.frame) })
        precondition(pop!.frame.maxY <= anchorFrame.minY)
        precondition(detailView!.bounds.size == PanelLayout.size)
        if !blend {
            let button = nativeSettingsButton!
            precondition(button.frame == settingsRect)
            let original = Language.current
            for language in [Language.chinese,.english] {
                Language.current = language
                button.title = settingsTitle
                precondition(button.intrinsicContentSize.width <= settingsRect.width)
            }
            Language.current = original
            button.title = settingsTitle
        }
        button.performClick(nil)
        precondition(!expanded && !panelVisible && visibleSlots == 0..<2 && outsideClick == nil)
        asleep = true
        configurePanels(notch:nil)
        reveal()
        precondition(!expanded && refresh == nil)
        asleep = false
        configurePanels(notch:nil)
        precondition(statusItem === item && refresh != nil)
    }
    print("Menu bar fallback checks passed")
    checkDiagnosticWindow()
    mode = .compact
    configurePanels()
    precondition(statusItem != nil && !strip.isVisible)
    mode = .pinned
    configurePanels()
    guard strip.isVisible else {
        print("Notch-only tests skipped on this display.")
        return
    }
    precondition(statusItem == nil && slots == saved)
    let timer = refresh!
    let original = timer.fireDate
    reveal()
    precondition(refresh === timer && timer.fireDate.timeIntervalSinceNow <= 0.51)
    collapse()
    precondition(timer.fireDate == original && visibleSlots == 0..<2)
    reveal()
    asleep = true
    configurePanels()
    scheduleClose()
    collapse()
    precondition(refresh == nil && !expanded && !panelVisible && closeTimer?.isValid != true)
    asleep = false
    reveal(details:true)
    precondition(!expanded && !panelVisible && refresh == nil)

    for theme in [true,false] {
        blend = theme
        for choice in Mode.allCases where choice != .compact {
            mode = choice
            configurePanels()
            reveal()
            precondition(expanded && panelVisible == !mode.sideOnly)
            precondition((outsideClick != nil) == mode.click)
            reveal(details:true)
            precondition(panelVisible && visibleSlots == (mode.bottomOnly ? 2 : 0)..<6)
            collapse()
            precondition(!panelVisible && outsideClick == nil)
            precondition((refresh != nil) == (mode == .pinned))
        }
    }
    print("Panel lifecycle checks passed")
}

// Exercise both export paths without touching the user's clipboard or sending data.
private func checkDiagnosticWindow() {
    let oldLanguage = Language.current
    defer { Language.current = oldLanguage }
    Language.current = .english
    mode = .clickBelow
    configurePanels(notch:nil)
    reveal()
    let view = detailView!
    let point = view.convert(NSPoint(x:40,y:25),to:nil)
    let event = NSEvent.mouseEvent(with:.leftMouseDown,location:point,modifierFlags:[],
        timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:pop!.windowNumber,
        context:nil,eventNumber:0,clickCount:1,pressure:1)!
    view.mouseDown(with:event)
    let window = diagnosticWindow!
    precondition(!panelVisible && window.isVisible && window.reportText.isEmpty)
    showDiagnostics()
    precondition(window === diagnosticWindow)
    func waitForReport() {
        let deadline = Date(timeIntervalSinceNow:15)
        while window.report == nil && Date() < deadline { RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1)) }
        precondition(window.report != nil)
    }
    waitForReport()
    let report = window.report!
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    window.copyText(to:board)
    let drag = window.contentView!.subviews.compactMap{$0 as? ReportDragButton}.first!
    precondition(board.string(forType:.string) == window.reportText && drag.text == window.reportText)
    precondition(!drag.text.isEmpty && drag.payload.types == [.string])
    board.clearContents()
    precondition(board.writeObjects([drag.payload]))
    let editor = NSTextView(frame:NSRect(x:0,y:0,width:300,height:180))
    editor.isRichText = false
    precondition(editor.readSelection(from:board) && editor.string == window.reportText)
    window.togglePreview()
    let scroll = window.contentView!.subviews.compactMap{$0 as? NSScrollView}.first!
    precondition((scroll.documentView as! NSTextView).string == editor.string)
    let saved = prefs.object(forKey:"hideProcessNames")
    if prefs.bool(forKey:"hideProcessNames") == false { window.toggleNames() }
    window.copyText(to:board)
    let filtered = report.text(hidden:true)
    let filteredDrag = window.contentView!.subviews.compactMap{$0 as? ReportDragButton}.first!
    let filteredView = window.contentView!.subviews.compactMap{$0 as? NSScrollView}.first!
    precondition(board.string(forType:.string) == filtered && filteredDrag.text == filtered)
    precondition((filteredView.documentView as! NSTextView).string == filtered)
    prefs.set(saved,forKey:"hideProcessNames")
    window.start()
    precondition(window.reportText.isEmpty)
    waitForReport()
    precondition(window.reportText.contains(DiagnosticReport.Baseline(report).summary))
    window.start()
    asleep = true
    configurePanels()
    precondition(diagnosticWindow == nil && !window.isVisible && window.reportText.isEmpty)
    asleep = false
    print("Diagnostic window, plain text, rescan and sleep checks passed")
}
