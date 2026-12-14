import Cocoa

private func checkSpacing() {
    let notch = NSRect(x:663,y:950,width:185,height:32)
    func layout(_ l:CGFloat,_ r:CGFloat,_ previous:NotchLayout = .split,menu:MenuSpace = MenuSpace(left:100)) -> NotchLayout {
        NotchLayout.fit(notch,previous:previous,menu:menu) { $0 >= notch.minX-l && $0 < notch.maxX+r }
    }
    precondition(layout(100,100) == .split)
    precondition(layout(100,24) == .left && layout(24,100) == .right)
    precondition(layout(24,24) == .below)
    precondition(layout(100,42) == .split && layout(100,41) == .left)
    precondition(layout(100,43,.left) == .left && layout(100,48,.left) == .split)
    precondition(layout(100,43,.below) == .below && layout(100,48,.below) == .split)
    // Menus drawn directly in the bar cannot be distinguished by a window hit test.
    precondition(layout(100,100,menu:MenuSpace()) == .split)
    precondition(layout(100,24,menu:MenuSpace()) == .below)
    precondition(layout(100,24,menu:MenuSpace(left:69)) == .below)
    precondition(layout(100,100,menu:MenuSpace(left:0)) == .right)
    precondition(layout(100,100,menu:MenuSpace(left:0,rightBlocked:true)) == .below)
    precondition(layout(100,43,.left,menu:MenuSpace()) == .split)
    for l in stride(from:0,through:100,by:2) {
        for r in stride(from:0,through:100,by:2) {
            let placement = layout(CGFloat(l),CGFloat(r))
            let frame = placement.frame(notch)
            let folded = placement.frame(notch,showingReadings:false)
            let trigger = NSPoint(x:notch.midX,y:notch.midY)
            precondition(frame.contains(trigger) && folded.contains(trigger))
            precondition(folded == notch)
            if placement == .below {
                precondition(notch.contains(folded) && frame.contains(folded))
                precondition(frame.minY == notch.minY-notch.height && frame.width == folded.width)
            } else {
                if frame.minX < notch.minX { precondition(frame.minX >= notch.minX-CGFloat(l)+8) }
                if frame.maxX > notch.maxX { precondition(frame.maxX <= notch.maxX+CGFloat(r)-8) }
            }
            let x0 = placement.column(0,width:frame.width)
            let x1 = placement.column(1,width:frame.width)
            precondition(x0 >= 0 && x0+34 <= x1 && x1+34 <= frame.width)
        }
    }
    print("Notch spacing and layout stability checks passed")
}

func runPanelTests() {
    checkSpacing()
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
            precondition(showingReadings == (choice == .pinned))
            if !showingReadings { precondition(strip.frame == notchArea) }
            reveal()
            precondition(showingReadings == !choice.bottomOnly)
            if choice.bottomOnly { precondition(strip.frame == notchArea) }
            precondition(expanded && panelVisible == !mode.sideOnly)
            precondition((outsideClick != nil) == mode.click)
            reveal(details:true)
            precondition(panelVisible && visibleSlots == (mode.bottomOnly ? 2 : 0)..<6)
            collapse()
            precondition(showingReadings == (choice == .pinned))
            if !showingReadings { precondition(strip.frame == notchArea) }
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
