import Cocoa
import QuartzCore
import CoreText
import ApplicationServices
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let mint = NSColor(srgbRed:0.38,green:0.93,blue:0.81,alpha:1)
let blue = NSColor(srgbRed:0.52,green:0.77,blue:1,alpha:1)
var traffic = Traffic()
var slots = loadSlots(.standard)
var readings = Array(repeating:Reading.value("","—"),count:slots.count)
enum Mode: Int, CaseIterable {
    case pinned, sides, below, clickSides, clickBelow, compact
    var click:Bool { self == .clickSides || self == .clickBelow }
    var sideOnly:Bool { self == .sides || self == .clickSides }
    var bottomOnly:Bool { self == .below || self == .clickBelow }
    var title:String {
        switch self {
        case .compact: return tr("菜单栏紧凑显示","Compact Menu Bar")
        case .pinned: return tr("常驻两侧","Always Show Sides")
        case .sides: return tr("悬停显示两侧","Hover for Sides")
        case .below: return tr("悬停显示下方","Hover for Panel")
        case .clickSides: return tr("单击显示两侧","Click for Sides")
        case .clickBelow: return tr("单击显示下方","Click for Panel")
        }
    }
}
let prefs = UserDefaults.standard
var mode = Mode(rawValue:prefs.integer(forKey:"mode")) ?? .pinned
var blend = prefs.bool(forKey:"blend")
var outsideClick: Any?
var expanded = false, inMenu = false

// The four columns share their centers across the readings and footer.
enum PanelLayout {
    static let column: CGFloat = 80
    static let inset: CGFloat = 12
    static let titleY: CGFloat = 17
    static let valueY: CGFloat = 38
    static let divider: CGFloat = 56
    static let size = NSSize(width:2*inset+4*column,height:divider+32)
    static let footerY = (divider+size.height)/2
    static func cell(_ i:Int) -> NSRect {
        NSRect(x:inset+column*CGFloat(i),y:0,width:column,height:divider)
    }
    static let usage = NSRect(x:inset,y:divider+1,width:3*column,height:size.height-divider-2)
    static let settings = NSRect(x:cell(3).minX+4,y:footerY-10,width:column-8,height:20)
}
let repositoryURL = URL(string:"https://github.com/ByteChos1n/NotchVitals")!
var settingsTitle:String { tr("设置 ▾","Settings ▾") }
func colorName(_ dark:Bool) -> String { dark ? tr("融入","Blend") : tr("原生","Native") }
let settingsRect = PanelLayout.settings

// All distances are in menu bar points. Keep the camera as the panel anchor
// even when both readings need to move to the same side.
enum NotchLayout {
    case split, left, right, below

    static let wing: CGFloat = 34
    static let gap: CGFloat = 8
    static let pair = 2*wing+gap
    static let singleSpace = wing+gap, pairSpace = pair+gap

    static func fit(_ notch:NSRect, previous:Self = .split, menu:MenuSpace, free:(CGFloat)->Bool) -> Self {
        func clear(_ edge:CGFloat,_ direction:CGFloat,_ offsets:[CGFloat]) -> Bool {
            offsets.allSatisfy { free(edge+direction*$0) }
        }
        let single: [CGFloat] = [singleSpace-0.5,30,18,6]
        let extra: [CGFloat] = [pairSpace-0.5,72,60,48]
        let left = menu.left >= singleSpace && clear(notch.minX,-1,single)
        let right = !menu.rightBlocked && clear(notch.maxX,1,single)
        func fitsLeft() -> Bool { menu.left >= pairSpace && clear(notch.minX,-1,extra) }
        if left && right {
            // Let a changing badge gain another six points before moving back.
            let restore = wing + gap + 5.5
            if previous == .below && (!free(notch.maxX+restore) || !free(notch.minX-restore)) { return .below }
            if previous == .left && !free(notch.maxX+restore) && fitsLeft() { return .left }
            if previous == .right && !free(notch.minX-restore) && clear(notch.maxX,1,extra) { return .right }
            return .split
        }
        if left && fitsLeft() { return .left }
        if right && clear(notch.maxX,1,extra) { return .right }
        return .below
    }

    func frame(_ notch:NSRect, showingReadings:Bool = true) -> NSRect {
        guard showingReadings else { return notch }
        var f = notch
        switch self {
        case .split: return f.insetBy(dx:-Self.wing,dy:0)
        case .left: f.origin.x -= Self.pair; f.size.width += Self.pair
        case .right: f.size.width += Self.pair
        case .below:
            // Keep the full trigger on the camera as the lower row appears.
            f.origin.y -= notch.height
            f.size.height += notch.height
        }
        return f
    }

    func column(_ i:Int,width:CGFloat) -> CGFloat {
        if self == .split { return i == 0 ? 1 : width-Self.wing-1 }
        let start = self == .right ? width-Self.pair : (self == .below ? floor((width-Self.pair)/2) : 0)
        return start + (i == 0 ? 2 : Self.pair-Self.wing-2)
    }
}

// App menus share the menu bar window. Without a verified gap, never expand
// farther into the app menu than the usual single reading.
struct MenuSpace:Equatable {
    var left = NotchLayout.singleSpace
    var rightBlocked = false

    @concurrent static func read(_ pid:pid_t, notch:NSRect, y:CGFloat) async -> Self {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.04)
        func role(_ x:CGFloat) -> String? {
            var hit:AXUIElement?, value:CFTypeRef?
            guard AXUIElementCopyElementAtPosition(app,Float(x),Float(y),&hit) == .success, let hit else { return nil }
            AXUIElementSetMessagingTimeout(hit,0.04)
            guard AXUIElementCopyAttributeValue(hit,kAXRoleAttribute as CFString,&value) == .success else { return nil }
            return value as? String
        }
        var room = Self()
        let left = role(notch.minX-NotchLayout.singleSpace+0.5)
        if left == kAXMenuBarItemRole { room.left = 0 }
        else if left == kAXMenuBarRole && role(notch.minX-NotchLayout.pairSpace+0.5) == kAXMenuBarRole {
            room.left = NotchLayout.pairSpace
        }
        room.rightBlocked = role(notch.maxX+6) == kAXMenuBarItemRole
        return room
    }
}
var notchArea:NSRect?
var stripLayout:NotchLayout = .split
var statusItem: NSStatusItem?
var clickToToggle: Bool { statusItem != nil || mode.click }
var showingReadings:Bool { mode == .pinned || (mode.sideOnly && expanded) }

func updateStatus() {
    guard let button = statusItem?.button else { return }
    let pair = readings.prefix(2)
    let image = NSImage(size:NSSize(width:78,height:22),flipped:true) { _ in
        func line(_ text:String,_ x:Int,_ y:Int,_ size:CGFloat) {
            let font = NSFont.monospacedDigitSystemFont(ofSize:size,weight:.medium)
            let style: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:NSColor.black]
            let width = text.size(withAttributes:style).width
            text.draw(at:NSPoint(x:CGFloat(x)+(39-width)/2,y:CGFloat(y)),withAttributes:style)
        }
        for (i,reading) in pair.enumerated() {
            let x = i*39
            switch reading {
            case let .value(title,value):
                line(value,x,-1,11)
                line(title,x,11,8)
            case let .rates(up,down):
                line("↑"+up.digits+up.unit.prefix(1),x,0,9)
                line("↓"+down.digits+down.unit.prefix(1),x,10,9)
            }
        }
        return true
    }
    image.isTemplate = true
    button.image = image
}

final class Display:NSView {
 @objc func statusClick() {
    let event = app.currentEvent
    if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
        settings()
    } else if expanded { collapse() } else { reveal() }
 }
 override var isFlipped:Bool {true}
 var detail = false
 private var rowY:CGFloat { !detail && stripLayout == .below ? bounds.height/2 : 0 }
 override func mouseEntered(with event:NSEvent) {
    if !clickToToggle && diagnosticWindow == nil { reveal() }
 }
 override func resetCursorRects() {
    if detail {
        addCursorRect(NSRect(x:0,y:0,width:bounds.width,height:PanelLayout.divider),cursor:.pointingHand)
    }
 }
 override func mouseExited(with event:NSEvent) { scheduleClose() }
 override func rightMouseDown(with event:NSEvent) { settings() }
 override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }

 @objc func settings() {
    guard !inMenu else { return }
    inMenu = true
    closeTimer?.invalidate()
    let menu = NSMenu()
    func option(_ parent:NSMenu, _ title:String, _ checked:Bool = false, _ action:@escaping () -> Void) {
        let item = parent.addItem(withTitle:title,action:#selector(choose(_:)),keyEquivalent:"")
        item.state = checked ? .on : .off
        item.target = self
        item.representedObject = action
    }
    func submenu(_ title:String) -> NSMenu {
        let sub = NSMenu(title:title)
        menu.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = sub
        return sub
    }
    func save(_ list:[Metric]) {
        slots = list
        prefs.set(list.map(\.rawValue),forKey:"slots")
        configurePanels()
    }
    if notchFrame() != nil {
        let modes = submenu(tr("显示方式   ","Display   ") + mode.title)
        for m in Mode.allCases {
            option(modes,m.title,m == mode) { mode = m; prefs.set(m.rawValue,forKey:"mode"); configurePanels() }
        }
    }
    let colors = submenu(tr("配色方案   ","Theme   ") + colorName(blend))
    for flag in [false,true] {
        option(colors,colorName(flag),flag == blend) { blend = flag; prefs.set(flag,forKey:"blend"); configurePanels() }
    }
    let languages = submenu("语言 / Language")
    for language in Language.allCases {
        option(languages,language.title,language == Language.current) {
            guard Language.current != language else { return }
            Language.current = language
            prefs.set(language.rawValue,forKey:"language")
            nativeSettingsButton?.title = settingsTitle
            configurePanels()
        }
    }
    menu.addItem(.separator())
    menu.addItem(.sectionHeader(title:tr("自定义显示","Customize")))
    let presetMenu = submenu(tr("快速布局","Presets"))
    for (title,list) in presets { option(presetMenu,title,list == slots) { save(list) } }
    for (i,metric) in slots.enumerated() {
        if i == 2 { menu.addItem(.separator()) }
        let position = statusItem != nil && i < 2 ? tr("菜单栏 ","Menu Bar ") + String(i+1) : positions[i]
        let sub = submenu(position+"   "+metric.names.0)
        for m in Metric.allCases {
            if [.ram,.network,.battery].contains(m) { sub.addItem(.separator()) }
            option(sub,m.names.0,m == metric) { slots[i] = m; save(slots) }
        }
    }
    menu.addItem(.separator())
    option(menu,tr("查看详情","Show Details")) { DispatchQueue.main.async { reveal(details:true); scheduleClose() } }
    option(menu,tr("性能诊断…","Performance Check…")) { DispatchQueue.main.async { showDiagnostics() } }
    let project = submenu(tr("支持开源项目","Support NotchVitals"))
    project.addItem(.sectionHeader(title:tr("NotchVitals · 为 MacBook 刘海而生","NotchVitals · Made for the MacBook notch")))
    project.addItem(.sectionHeader(title:tr("喜欢它？推荐给朋友，帮开源项目成长","Share this open-source app with a friend.")))
    option(project,tr("复制项目链接","Copy Project Link")) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(repositoryURL.absoluteString,forType:.string)
    }
    option(project,tr("☆ 在 GitHub 上点个 Star ↗","☆ Star on GitHub ↗")) {
        NSWorkspace.shared.open(repositoryURL)
    }
    menu.addItem(.separator())
    option(menu,tr("退出 NotchVitals","Quit NotchVitals")) { app.terminate(nil) }
    let frame = anchorFrame
    let anchor = NSPoint(x:frame.midX,y:panelVisible ? popFrame.minY-2 : frame.minY-4)
    menu.popUp(positioning:nil, at:strip.isVisible || statusItem != nil ? anchor : NSEvent.mouseLocation, in:nil)
    inMenu = false
    if strip.isVisible && !mode.click && overStrip(NSEvent.mouseLocation) { reveal() }
    scheduleClose()
 }
 @objc func choose(_ item:NSMenuItem) { (item.representedObject as? () -> Void)?() }
 // Each screen position owns one line. Replacing a reading releases the old glyphs.
 private struct TextRun {
    let text:String
    let font:NSFont
    let line:CTLine
    let width:CGFloat
    let ascent:CGFloat
 }
 private var lines = [Int:TextRun]()
 private var fonts = [Int:NSFont]()

 private func font(_ size:CGFloat, digits:Bool) -> NSFont {
    let key = Int(size*2)*4 + (blend ? 2 : 0) + (digits ? 1 : 0)
    if let f = fonts[key] { return f }
    let bold = blend && (!detail || size > 10)
    let weight:NSFont.Weight = bold ? .semibold : (detail ? .medium : .regular)
    let f = digits ? NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight)
                   : NSFont.systemFont(ofSize:size,weight:weight)
    fonts[key] = f
    return f
 }

 private func text(_ string:String, at point:NSPoint, font:NSFont, color:NSColor, width:CGFloat = 0, center:Bool = true) {
    let key = Int(point.x*2)*256 + Int(point.y*2)
    let run:TextRun
    if let old = lines[key], old.text == string, old.font === font {
        run = old
    } else {
        let attr:NSAttributedString.Key = NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:string,attributes:[.font:font,attr:true]))
        run = TextRun(text:string,font:font,line:line,width:CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil)),ascent:font.ascender)
        lines[key] = run
    }
    let scale = width > 0 && run.width > width-2 ? (width-2)/run.width : 1
    let left = point.x + (center && width > 0 ? (width-run.width*scale)/2 : 0)
    // Panel coordinates are optical centers. The narrow menu strip uses top offsets.
    let baseline = point.y + (detail ? font.capHeight*scale/2 : run.ascent*scale + font.pointSize*(1-scale)/2)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    ctx.saveGState()
    ctx.translateBy(x:(left*2).rounded()/2,y:(baseline*2).rounded()/2)
    ctx.scaleBy(x:scale,y:-scale)
    ctx.textMatrix = .identity
    ctx.textPosition = .zero
    color.setFill()
    CTLineDraw(run.line,ctx)
    ctx.restoreGState()
 }

 func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ size:CGFloat,_ color:NSColor) {
    text(s,at:NSPoint(x:x,y:y),font:font(size,digits:blend || detail),color:color,width:width)
 }
 func drawRates(_ up:Rate, _ down:Rate, at x:CGFloat, tint:NSColor) {
    let font = self.font(detail ? 12 : 9.5,digits:true)
    let arrowX = x + (detail ? 13 : 4)
    let textX = x + (detail ? 18 : 8)
    let half:CGFloat = detail ? 4 : 3.5
    let wing:CGFloat = detail ? 2.5 : 2
    for row in 0...1 {
        let rate = row == 0 ? up : down
        let mid:CGFloat = detail ? (row == 0 ? PanelLayout.titleY : PanelLayout.valueY) : rowY+CGFloat(10+row*12)
        let color = blend ? (row == 0 ? mint : blue) : tint
        let dir:CGFloat = row == 0 ? -1 : 1
        let tip = NSPoint(x:arrowX,y:mid+dir*half)
        let shoulder = tip.y-dir*wing
        let path = NSBezierPath()
        path.lineWidth = detail ? 1.25 : 1
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to:NSPoint(x:arrowX-wing,y:shoulder))
        path.line(to:tip)
        path.line(to:NSPoint(x:arrowX+wing,y:shoulder))
        path.move(to:tip)
        path.line(to:NSPoint(x:arrowX,y:mid-dir*half))
        color.setStroke()
        path.stroke()
        let y = detail ? mid : mid - font.ascender + font.capHeight/2
        let origin = NSPoint(x:textX,y:(y*2).rounded()/2)
        let digits = detail ? rate.digits : rate.digits + rate.unit.prefix(1)
        // Keep the arrow gap fixed and fit wide values such as 999M inside the wing.
        text(digits,at:origin,font:font,color:color,width:26,center:detail)
        if detail && !rate.unit.isEmpty {
            let unitFont = self.font(10,digits:false)
            let unitColor = blend ? color.withAlphaComponent(0.82) : NSColor.secondaryLabelColor
            text(rate.unit,at:NSPoint(x:x+46,y:mid+(font.capHeight-unitFont.capHeight)/2),font:unitFont,color:unitColor)
        }
    }
 }
 override func draw(_ rect:NSRect){
 let w = bounds.width
 NSColor.clear.setFill(); rect.fill(using:.copy)
 if !detail {
 // A clear pixel in a borderless window can pass mouse events to the menu bar.
 NSColor.white.withAlphaComponent(1.0 / 255).setFill()
 NSRect(x:0,y:0,width:w,height:bounds.height-rowY).fill()
 if !showingReadings { return }
 if rowY > 0 { NSBezierPath(rect:NSRect(x:0,y:rowY,width:w,height:rowY)).addClip() }
 if blend || stripLayout == .below {
    (blend ? NSColor.black : .windowBackgroundColor).setFill()
    let width = stripLayout == .below ? NotchLayout.pair : w
    let body = NSRect(x:floor((w-width)/2),y:rowY-10,width:width,height:bounds.height-rowY+10)
    NSBezierPath(roundedRect:body,xRadius:10,yRadius:10).fill()
 }
 } else if blend {
    NSColor.black.setFill()
    NSBezierPath(roundedRect:bounds,xRadius:16,yRadius:16).fill()
 }
 for i in (detail ? 2..<6 : 0..<2) {
    let x:CGFloat = detail ? PanelLayout.cell(i-2).minX : stripLayout.column(i,width:w)
    if detail && !needsToDraw(PanelLayout.cell(i-2)) { continue }
    if !detail && !rect.intersects(NSRect(x:x,y:0,width:34,height:bounds.height)) { continue }
    let native:NSColor = detail || stripLayout == .below ? .labelColor : .black.withAlphaComponent(0.81)
    let tint = blend ? (i == 0 || i == 2 || i == 3 ? mint : blue) : native
    switch readings[i] {
    case let .rates(up,down): drawRates(up,down,at:x,tint:tint)
    case let .value(title,value):
        if detail {
            label(title,x,PanelLayout.titleY,PanelLayout.column,11,tint.withAlphaComponent(blend ? 0.85 : 0.82))
            label(value,x,PanelLayout.valueY,PanelLayout.column,blend ? 18 : 17,tint)
        } else {
            label(title,x,rowY+(blend ? 1.5 : 18.5),34,blend ? 9 : 7,tint)
            label(value,x,rowY+(blend ? 12 : 6.5),34,blend && i == 0 ? 12 : 11,tint)
        }
    }
 }
 guard detail else {
    if stripLayout != .split {
        let divider = stripLayout.column(1,width:w)-2
        (blend ? NSColor.white : .black).withAlphaComponent(0.22).setFill()
        NSRect(x:divider,y:rowY+7,width:0.5,height:bounds.height-rowY-14).fill()
    }
    return
 }
 (blend ? NSColor.white.withAlphaComponent(0.16) : NSColor.separatorColor).setFill()
 let margin = w-settingsRect.maxX
 NSRect(x:margin,y:PanelLayout.divider,width:w-2*margin,height:0.5).fill()
 for i in 1...3 { NSRect(x:PanelLayout.cell(i).minX,y:12,width:0.5,height:32).fill() }
 if needsToDraw(PanelLayout.usage) {
    let tint:NSColor = blend ? .lightGray : .secondaryLabelColor
    func field(_ i:Int,_ value:String) {
        label(value,PanelLayout.cell(i).minX,PanelLayout.footerY,PanelLayout.column,10,tint)
    }
    field(0,chipName+" · "+tr("本应用","App"))
    field(1,"CPU "+usage.cpu)
    field(2,tr("内存 ","RAM ")+usage.memory)
 }
 guard blend && needsToDraw(settingsRect) else { return }
 NSColor.white.withAlphaComponent(0.12).setFill()
 NSBezierPath(roundedRect:settingsRect,xRadius:10,yRadius:10).fill()
 label(settingsTitle,settingsRect.minX,settingsRect.midY,settingsRect.width,11,.white)
 }
 override func mouseDown(with event:NSEvent){
 let p = convert(event.locationInWindow,from:nil)
 if !detail && mode.click && !event.modifierFlags.contains(.control) {
    if expanded { collapse() } else { reveal() }
 } else if detail && p.y < PanelLayout.divider {
    showDiagnostics()
 } else if !detail || settingsRect.contains(p) { settings() }
 }
}
// Defer glass, button and tracking resources until the first expansion.
weak var nativeSettingsButton:NSButton?
var pop:NSPanel?
private var panels = [Bool:(window:NSPanel,view:Display)]()
var detailView: Display? { panels[blend]?.view }
var panelVisible: Bool { pop?.isVisible == true }
var anchorFrame: NSRect {
    if statusItem == nil, var anchor = notchArea {
        anchor.origin.y = strip.frame.minY
        return anchor
    }
    guard let item = statusItem, let screen = item.button?.window?.screen ?? NSScreen.main else { return strip.frame }
    let bounds = screen.frame
    if let frame = item.button?.window?.frame, bounds.intersects(frame),
       abs(frame.maxY-bounds.maxY) < 2 { return frame }
    // A crowded or transitioning menu bar can park the status window offscreen.
    let h = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
    return NSRect(x:bounds.maxX-172,y:bounds.maxY-h,width:1,height:h)
}
var popFrame: NSRect {
    let anchor = anchorFrame
    let screen = statusItem == nil ? strip.screen : (statusItem?.button?.window?.screen ?? NSScreen.main)
    let bounds = screen?.frame ?? anchor
    let size = PanelLayout.size
    let x = max(bounds.minX+4,min(anchor.midX-size.width/2,bounds.maxX-size.width-4))
    return NSRect(origin:NSPoint(x:x,y:anchor.minY-size.height-3),size:size)
}
func panel(_ detail:Bool)->NSPanel {
 let p = NSPanel(contentRect:detail ? popFrame : .zero,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
 p.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
 p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
 p.isOpaque=false; p.backgroundColor = .clear; p.hasShadow=detail
 p.hidesOnDeactivate=false
 p.animationBehavior = .none
 let view = Display()
 view.wantsLayer = true
 view.detail = detail
 if detail { panels[blend] = (p,view) }
 if detail && !blend {
    let glass = NSGlassEffectView(frame:NSRect(origin:.zero,size:popFrame.size))
    let settingsButton = NSButton(title:settingsTitle,target:view,action:#selector(Display.settings))
    glass.cornerRadius = 18
    glass.wantsLayer = true
    glass.layer?.cornerRadius = 18
    glass.layer?.cornerCurve = .continuous
    glass.layer?.borderWidth = 0.5
    glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
    view.frame = glass.bounds
    view.autoresizingMask = [.width,.height]
    glass.contentView = view
    p.contentView = glass
    nativeSettingsButton = settingsButton
    settingsButton.controlSize = .small
    settingsButton.frame = settingsRect
    view.addSubview(settingsButton)
 } else { p.contentView=view }
 view.addTrackingArea(NSTrackingArea(rect:.zero, options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited], owner:view, userInfo:nil))
 return p
}
let strip=panel(false)
var closeTimer: Timer?, refresh: Timer?
var originalFire: Date?
var asleep = false
var visibleSlots = 0..<0

var usage = AppUsage(cpu:"—",memory:"—")
var lastSnapshot = Snapshot(resetCPU:true,rates:.rates(.missing,.missing))
func sample(resetCPU:Bool = false, opening:Bool = false) {
    if visibleSlots.contains(2) {
        let next = appUsage(reset:opening)
        if next != usage {
            usage = next
            detailView?.setNeedsDisplay(PanelLayout.usage)
        }
    }
    // Reuse the pinned readings when adding detail slots between scheduled ticks.
    let reuse = opening && refresh != nil
    var snapshot = reuse ? lastSnapshot : Snapshot(resetCPU:resetCPU,rates:.rates(.missing,.missing))
    if reuse {
        snapshot.resetCPU = resetCPU
        if resetCPU { snapshot.cpu = cpuUsage(1) }
    }
    if slots[visibleSlots].contains(.network) && (!reuse || !slots.prefix(2).contains(.network)) {
        snapshot.rates = traffic.read()
    }
    var statusChanged = false
    for i in visibleSlots {
        if reuse && i < 2 { continue }
        let next = snapshot.read(slots[i],compact:i<2)
        guard next != readings[i] else { continue }
        readings[i] = next
        if i >= 2 { detailView?.setNeedsDisplay(PanelLayout.cell(i-2)) }
        else if statusItem != nil { statusChanged = true }
        else if let view = strip.contentView {
            // Always invalidate the entire side, including its label and background.
            let x = stripLayout.column(i,width:view.bounds.width)
            view.setNeedsDisplay(NSRect(x:x-1,y:0,width:NotchLayout.wing+2,height:view.bounds.height))
        }
    }
    if statusChanged { updateStatus() }
    if visibleSlots.lowerBound == 0 { lastSnapshot = snapshot }
}

// Change the sampling plan only on visibility or configuration changes.
func monitor(_ range:Range<Int>) {
    if range == visibleSlots { return }
    let old = slots[visibleSlots]
    visibleSlots = range
    guard !range.isEmpty else {
        refresh?.invalidate()
        refresh = nil
        originalFire = nil
        return
    }
    if range.count < old.count {
        if let originalFire { refresh?.fireDate = originalFire }
        originalFire = nil
        return
    }
    let entering = slots[range]
    let network = entering.contains(.network) && !old.contains(.network)
    let cpu = entering.contains(.cpu) && !old.contains(.cpu)
    if network { traffic.last = nil }
    let opening = range.contains(2) && !old.indices.contains(2)
    sample(resetCPU:cpu,opening:opening)
    // A newly opened panel needs a second sample for process CPU and rate counters.
    let next = Date(timeIntervalSinceNow:opening || cpu || network ? 0.5 : 2)
    if let refresh {
        if refresh.fireDate > next {
            originalFire = refresh.fireDate
            refresh.fireDate = next
        }
        return
    }
    let timer = Timer(fire:next,interval:2,repeats:true){ _ in
        originalFire = nil
        fitStrip()
        sample()
    }
    timer.tolerance = 0.2
    RunLoop.main.add(timer,forMode:.common)
    refresh = timer
}
func reveal(details:Bool = false) {
    closeTimer?.invalidate()
    guard !asleep && (strip.isVisible || statusItem != nil) && !inMenu else { return }
    let first = !expanded
    expanded = true
    if first && mode.sideOnly { fitStrip(menuChanged:true) }
    if first && clickToToggle {
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]) { _ in
            if !inMenu { collapse() }
        }
    }
    let showPanel = statusItem != nil || !mode.sideOnly || details || panelVisible
    monitor((statusItem == nil && mode.bottomOnly ? 2 : 0)..<(showPanel ? 6 : 2))
    if first && statusItem == nil && mode.sideOnly {
        strip.contentView?.needsDisplay = true
        animate(strip)
    }
    if showPanel && !panelVisible {
        let window = panels[blend]?.window ?? panel(true)
        pop = window
        if window.frame != popFrame { window.setFrame(popFrame,display:false) }
        detailView?.toolTip = tr("单击上方数据，进行 6 秒性能诊断","Click a reading for a 6-second performance check")
        detailView?.needsDisplay = true
        animate(window)
        window.orderFrontRegardless()
    }
}
func animate(_ panel:NSPanel) {
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
          let layer = panel.contentView?.layer else { return }
    // Keep the window stationary. Core Animation handles the transition.
    let fade = CABasicAnimation(keyPath:"opacity")
    fade.fromValue = 0.08
    fade.toValue = 1
    fade.duration = 0.17
    layer.add(fade,forKey:"reveal")
}
func overStrip(_ point:NSPoint) -> Bool {
    guard strip.frame.contains(point) else { return false }
    return stripLayout != .below || NSWindow.windowNumber(at:point,belowWindowWithWindowNumber:0) == strip.windowNumber
}
func scheduleClose() {
    closeTimer?.invalidate()
    guard expanded && !inMenu && !clickToToggle else { return }
    closeTimer = Timer.scheduledTimer(withTimeInterval:0.32,repeats:false){ _ in
        let point = NSEvent.mouseLocation
        if !overStrip(point) && !(panelVisible && popFrame.contains(point)) { collapse() }
    }
}
func dismiss() {
    if let token = outsideClick { NSEvent.removeMonitor(token); outsideClick = nil }
    expanded = false
    pop?.orderOut(nil)
}
func collapse() {
    guard expanded else { return }
    dismiss()
    monitor(statusItem != nil || mode == .pinned ? 0..<2 : 0..<0)
    if statusItem == nil && mode.sideOnly {
        fitStrip()
        strip.contentView?.display()
    }
}
func notchFrame() -> NSRect? {
    guard let s = NSScreen.screens.first(where:{$0.safeAreaInsets.top>0}),
          let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea, r.minX > l.maxX else { return nil }
    return NSRect(x:l.maxX,y:l.minY,width:r.minX-l.maxX,height:l.height)
}

private var menuSpace = MenuSpace()
private var menuCheck:Task<Void,Never>?
private let menuAccess = AXIsProcessTrusted() // Never request permission.

// Only check menu roles on app, screen or visibility changes, never on a timer.
func fitStrip(menuChanged:Bool = false) {
    guard !asleep, statusItem == nil, let notch = notchArea else { return }
    if menuChanged && menuAccess {
        menuCheck?.cancel()
        menuSpace = MenuSpace()
        if showingReadings, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           let top = NSScreen.screens.first?.frame.maxY {
            menuCheck = Task { @MainActor in
                let room = await MenuSpace.read(pid,notch:notch,y:top-notch.midY)
                guard !Task.isCancelled, notchArea == notch, showingReadings, menuSpace != room else { return }
                menuSpace = room
                fitStrip()
            }
        }
    }
    // Hidden modes keep only the camera as a trigger. No WindowServer probes.
    let next:NotchLayout = showingReadings ? placement(for:notch) : .split
    let target = next.frame(notch,showingReadings:showingReadings)
    guard next != stripLayout || strip.frame != target else { return }
    stripLayout = next
    strip.setFrame(target,display:false)
    strip.contentView?.needsDisplay = true
    if let pop, pop.isVisible, pop.frame != popFrame { pop.setFrame(popFrame,display:false) }
}

private func placement(for notch:NSRect) -> NotchLayout {
    let below = strip.isVisible ? strip.windowNumber : 0
    func owner(_ x:CGFloat) -> Int {
        NSWindow.windowNumber(at:NSPoint(x:x,y:notch.midY),belowWindowWithWindowNumber:below)
    }
    let bar = owner(notch.midX)
    return NotchLayout.fit(notch,previous:stripLayout,menu:menuSpace) { owner($0) == bar }
}

func configurePanels(notch fullFrame:NSRect? = notchFrame()){
    monitor(0..<0)
    closeTimer?.invalidate()
    dismiss()
    pop = nil
    if asleep || fullFrame == nil || mode == .compact { notchArea = nil }
    if asleep { diagnosticWindow?.close() }
    else { diagnosticWindow?.render() }
    guard !asleep, !NSScreen.screens.isEmpty else { strip.orderOut(nil); return }
    if prefs.object(forKey:"slots") == nil {
        slots = fullFrame == nil ? [.cpu,.ram,.temp,.fan,.used,.network] : presets[0].1
    }
    guard let fullFrame, mode != .compact else {
        strip.orderOut(nil)
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
            item.button?.target = strip.contentView
            item.button?.action = #selector(Display.statusClick)
            item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
            statusItem = item
        }
        statusItem?.button?.toolTip = tr("单击查看详情，右键打开设置","Click for details, right-click for settings")
        monitor(0..<2)
        updateStatus()
        return
    }
    if let item = statusItem {
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
    }
    if notchArea != fullFrame { stripLayout = .split }
    notchArea = fullFrame
    fitStrip(menuChanged:true)
    if mode == .pinned { monitor(0..<2) }
    strip.contentView?.display()
    strip.orderFrontRegardless()
}
#if PANEL_TESTS
runPanelTests()
#else
// A launch during display sleep misses the earlier sleep notification.
asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
configurePanels()
NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,object:nil,queue:.main){_ in configurePanels()}
let workspace = NSWorkspace.shared.notificationCenter
for event in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
    workspace.addObserver(forName:event,object:nil,queue:.main){ _ in fitStrip(menuChanged:true) }
}
workspace.addObserver(forName:NSWorkspace.screensDidSleepNotification,object:nil,queue:.main){_ in asleep=true;configurePanels()}
workspace.addObserver(forName:NSWorkspace.screensDidWakeNotification,object:nil,queue:.main){_ in asleep=false;configurePanels()}
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        DispatchQueue.main.async { (strip.contentView as? Display)?.settings() }
        return false
    }
}
let delegate = AppDelegate()
app.delegate = delegate
app.run()
#endif
