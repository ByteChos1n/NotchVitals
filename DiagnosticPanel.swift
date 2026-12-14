import Cocoa

private final class TopDownView:NSView {
    override var isFlipped:Bool { true }
}

// Advertise only plain text. A drag never changes the general clipboard.
final class ReportDragButton:NSButton, NSDraggingSource {
    var text = ""
    var payload:NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(text,forType:.string)
        return item
    }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) { isHighlighted = true }
    override func mouseUp(with event:NSEvent) {
        guard isHighlighted else { return }
        isHighlighted = false
        if bounds.contains(convert(event.locationInWindow,from:nil)) { performClick(nil) }
    }
    override func mouseDragged(with event:NSEvent) {
        guard isHighlighted, !text.isEmpty else { return }
        isHighlighted = false
        let item = NSDraggingItem(pasteboardWriter:payload)
        let image = NSImage(size:bounds.size)
        if let rep = bitmapImageRepForCachingDisplay(in:bounds) {
            cacheDisplay(in:bounds,to:rep)
            image.addRepresentation(rep)
        }
        item.setDraggingFrame(bounds,contents:image)
        beginDraggingSession(with:[item],event:event,source:self)
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext) -> NSDragOperation { .copy }
}

var diagnosticWindow:DiagnosticPanel?

func showDiagnostics() {
    guard !asleep else { return }
    collapse()
    if let window = diagnosticWindow {
        window.orderFrontRegardless()
        return
    }
    let window = DiagnosticPanel()
    diagnosticWindow = window
    window.orderFrontRegardless()
    window.start()
}

final class DiagnosticPanel:NSPanel, NSWindowDelegate {
    private var scan:Task<Void,Never>?
    private(set) var report:DiagnosticReport?
    private var previous:DiagnosticReport.Baseline?
    private var preview = false
    private var hiddenNames = prefs.bool(forKey:"hideProcessNames")
    private let progress = NSProgressIndicator()
    private let message = NSTextField(labelWithString:"")
    private var copyButton:NSButton?
    private(set) var reportText = ""
    private let width:CGFloat = 504
    private let height:CGFloat = 458

    init() {
        super.init(contentRect:NSRect(x:0,y:0,width:width,height:height),
                   styleMask:[.titled,.closable,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        delegate = self
        let anchor = popFrame
        let screen = NSScreen.screens.first{$0.frame.contains(NSPoint(x:anchor.midX,y:anchor.midY))} ?? NSScreen.main
        if let screen {
            let area = screen.visibleFrame.insetBy(dx:8,dy:8)
            let x = min(area.maxX-frame.width,max(area.minX,anchor.midX-frame.width/2))
            let y = min(area.maxY-frame.height,max(area.minY,anchor.maxY-frame.height))
            setFrameOrigin(NSPoint(x:x,y:y))
        }
    }

    func windowWillClose(_ notification:Notification) {
        scan?.cancel()
        scan = nil
        report = nil
        reportText = ""
        previous = nil
        contentView = nil
        copyButton = nil
        if diagnosticWindow === self { diagnosticWindow = nil }
    }
    override func cancelOperation(_ sender:Any?) { close() }

    @objc func start() {
        scan?.cancel()
        if let report { previous = DiagnosticReport.Baseline(report) }
        report = nil
        preview = false
        progress.doubleValue = 0
        render()
        scan = Task { @MainActor [weak self] in
            var samples = [DiagnosticSample]()
            do {
                for i in 0...DiagnosticReport.intervals {
                    if i > 0 { try await Task.sleep(for:.seconds(DiagnosticReport.seconds)) }
                    let sample = try await DiagnosticSample.read(first:i==0)
                    samples.append(sample)
                    self?.progress.doubleValue = Double(i)
                    self?.updateProgress()
                }
                self?.finish(DiagnosticReport(samples))
            } catch is CancellationError {
                return
            } catch {
                self?.finish(nil)
            }
        }
    }

    func finish(_ result:DiagnosticReport?) {
        scan = nil
        report = result
        render()
        if result == nil {
            message.stringValue = tr("采样中断，请重试。","Sample interrupted. Please retry.")
            button(tr("重试","Retry"),#selector(start),NSRect(x:198,y:347,width:108,height:28))
        }
    }

    private func updateProgress() {
        let step = Int(progress.doubleValue)
        message.stringValue = tr("正在对比 CPU 和温度","Comparing CPU and temperature")+"  ·  \(step) / \(DiagnosticReport.intervals)"
    }

    @objc func togglePreview() { preview.toggle(); render() }
    @objc func toggleNames() {
        hiddenNames.toggle()
        prefs.set(hiddenNames,forKey:"hideProcessNames")
        render()
    }
    @objc func copyReport() { copyText(to:.general) }
    func copyText(to board:NSPasteboard) {
        guard !reportText.isEmpty else { return }
        board.clearContents()
        copyButton?.title = board.setString(reportText,forType:.string) ? tr("已复制","Copied") : tr("请重试","Retry")
    }

    private var accent:NSColor { blend ? mint : .controlAccentColor }
    private var secondary:NSColor { .secondaryLabelColor }

    @discardableResult private func label(_ text:String,_ frame:NSRect,_ size:CGFloat = 12,
            _ color:NSColor = .labelColor,align:NSTextAlignment = .left,
            weight:NSFont.Weight = .regular,digits:Bool = false,wrap:Bool = false) -> NSTextField {
        let field = wrap ? NSTextField(wrappingLabelWithString:text) : NSTextField(labelWithString:text)
        field.font = digits ? .monospacedDigitSystemFont(ofSize:size,weight:weight) : .systemFont(ofSize:size,weight:weight)
        field.textColor = color
        field.frame = frame
        field.alignment = align
        if !wrap { field.lineBreakMode = .byTruncatingTail }
        contentView?.addSubview(field)
        return field
    }

    @discardableResult private func button(_ title:String,_ action:Selector,_ frame:NSRect) -> NSButton {
        let b = NSButton(title:title,target:self,action:action)
        b.frame = frame
        contentView?.addSubview(b)
        return b
    }

    private func box(_ rect:NSRect, radius:CGFloat = 0) {
        let view = NSView(frame:rect)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.gray.withAlphaComponent(radius > 0 ? 0.12 : 0.24).cgColor
        view.layer?.cornerRadius = radius
        contentView?.addSubview(view)
    }

    func render() {
        appearance = blend ? NSAppearance(named:.darkAqua) : nil
        backgroundColor = blend ? NSColor(white:0.075,alpha:1) : .windowBackgroundColor
        title = tr("性能诊断","Performance Check")+"  ·  NotchVitals"
        let root = TopDownView(frame:NSRect(x:0,y:0,width:width,height:height))
        contentView = root
        copyButton = nil
        reportText = ""
        guard let report else {
            label(tr("6 秒性能采样","6-second performance check"),NSRect(x:20,y:140,width:464,height:30),20,
                  align:.center,weight:.semibold)
            progress.frame = NSRect(x:82,y:196,width:340,height:12)
            progress.isIndeterminate = false
            progress.maxValue = Double(DiagnosticReport.intervals)
            root.addSubview(progress)
            message.frame = NSRect(x:20,y:218,width:464,height:22)
            message.alignment = .center
            updateProgress()
            root.addSubview(message)
            label(tr("仅在本机采样，关闭窗口即可停止。","Runs locally. Close the window to stop."),NSRect(x:20,y:261,width:464,height:20),12,secondary,align:.center)
            button(tr("关闭","Close"),#selector(performClose(_:)),NSRect(x:198,y:304,width:108,height:28))
            return
        }
        label(report.hardware,NSRect(x:20,y:previous == nil ? 16 : 5,width:344,height:20),13,weight:.medium)
        if let previous { label(previous.summary,NSRect(x:20,y:25,width:350,height:17),11,secondary) }
        button(tr("重新采样","Rescan"),#selector(start),NSRect(x:382,y:10,width:102,height:28))
        reportText = report.text(hidden:hiddenNames,previous:previous)
        if preview { showText(reportText) } else { showSummary(report) }
        box(NSRect(x:20,y:369,width:464,height:1))
        let privacy = NSButton(checkboxWithTitle:tr("隐藏进程名","Hide process names"),target:self,action:#selector(toggleNames))
        privacy.frame = NSRect(x:20,y:377,width:235,height:24)
        privacy.state = hiddenNames ? .on : .off
        root.addSubview(privacy)
        button(preview ? tr("返回概览","Summary") : tr("预览报告","Preview Text"),#selector(togglePreview),
               NSRect(x:362,y:376,width:122,height:26))
        let drag = ReportDragButton(title:tr("拖到 AI 对话框","Drag to AI Chat"),target:self,action:#selector(copyReport))
        drag.text = reportText
        drag.image = NSImage(systemSymbolName:"hand.draw",accessibilityDescription:nil)
        drag.imagePosition = .imageLeading
        drag.toolTip = tr("拖出纯文本，或单击复制。不会自动上传。","Drag plain text or click to copy. Nothing is uploaded automatically.")
        drag.frame = NSRect(x:20,y:411,width:226,height:30)
        root.addSubview(drag)
        copyButton = button(tr("复制给 AI","Copy for AI"),#selector(copyReport),NSRect(x:258,y:411,width:226,height:30))
        copyButton?.bezelColor = .controlAccentColor
    }

    private func showText(_ text:String) {
        let scroll = NSScrollView(frame:NSRect(x:20,y:50,width:464,height:306))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = NSTextView(frame:NSRect(origin:.zero,size:scroll.contentSize))
        view.isEditable = false
        view.isRichText = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width:8,height:8)
        view.font = .systemFont(ofSize:13)
        view.string = text
        scroll.documentView = view
        contentView?.addSubview(scroll)
    }

    private func showSummary(_ r:DiagnosticReport) {
        let fan = r.samples.map(\.fan).filter(\.isFinite).max() ?? .nan
        let stats = [(tr("整机 CPU","System CPU"),DiagnosticReport.percent(r.cpu)),
                     (tr("CPU 均温","CPU Temp"),r.temperature),
                     (tr("最高热压力","Peak Thermal State"),r.peakHeat.heat),
                     (tr("风扇最高转速","Peak Fan"),DiagnosticReport.number(fan," RPM"))]
        box(NSRect(x:20,y:48,width:464,height:58),radius:12)
        for (i,pair) in stats.enumerated() {
            let x = 20+CGFloat(i)*116
            label(pair.0,NSRect(x:x,y:56,width:116,height:16),11,secondary,align:.center)
            let hot = i == 2 && (r.peakHeat.thermal == .serious || r.peakHeat.thermal == .critical)
            label(pair.1,NSRect(x:x,y:75,width:116,height:22),15,hot ? .systemOrange : (i < 2 ? accent : .labelColor),
                  align:.center,weight:.semibold,digits:true)
        }
        let headings = [tr("进程（同名合计）","Process group"),tr("全程均值","Average"),
                        tr("第 1 段","First"),tr("第 2 段","Middle"),tr("第 3 段","Last")]
        func cell(_ col:Int,_ y:CGFloat) -> NSRect {
            NSRect(x:col == 0 ? 20 : 204+CGFloat(col-1)*70,y:y,width:col == 0 ? 178 : 70,height:19)
        }
        for (i,title) in headings.enumerated() {
            label(title,cell(i,120),11,secondary,align:i == 0 ? .left : .right,weight:.medium)
        }
        box(NSRect(x:20,y:140,width:464,height:1))
        for (i,g) in r.groups.enumerated() {
            let y = 147+CGFloat(i)*23
            let name = label(g.title(i+1,hidden:hiddenNames),cell(0,y),12,weight:.medium)
            if !hiddenNames {
                let hint = g.leadingPID.map { tr("末次采样仍可见，组内最高占用 PID ","Top PID at last sample ")+String($0) }
                    ?? tr("最高占用进程在末次采样时已不可见","Top process no longer visible at last sample")
                name.toolTip = g.name+" · "+hint
            }
            for (j,value) in ([g.average]+g.values).enumerated() {
                label(DiagnosticReport.percent(value),cell(j+1,y),12,j == 0 ? accent : .labelColor,
                      align:.right,weight:j == 0 ? .semibold : .regular,digits:true)
            }
        }
        if r.groups.isEmpty {
            let empty = r.matched ? tr("可读进程均未达到 0.05%","No observed group reached 0.05%") : tr("没有可比较的进程样本","No comparable processes")
            label(empty,NSRect(x:20,y:185,width:464,height:20),13,secondary,align:.center)
        }
        let gap = r.coverageWarning == nil ? "" : tr("   ·   部分负载未覆盖","   ·   Partial CPU coverage")
        label(tr("进程 100% = 1 核   ·   末次可读 ","100% = one core   ·   Readable ")+r.coverage+"   ·   "+r.elapsed+gap,
              NSRect(x:20,y:264,width:464,height:18),11,secondary).toolTip = r.coverageWarning
        box(NSRect(x:20,y:288,width:464,height:1))
        label(r.finding(hidden:hiddenNames),NSRect(x:20,y:297,width:464,height:35),12,weight:.medium,wrap:true)
        label(r.heatNote,NSRect(x:20,y:331,width:464,height:33),11.5,secondary,wrap:true)
    }
}
