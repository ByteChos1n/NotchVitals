import Foundation

func checkDiagnosis() {
    let original = Language.current
    defer { Language.current = original }
    Language.current = .english
    typealias Counter = ProcessFrame.Counter
    func sample(_ time:UInt64,_ records:[pid_t:Counter],cpu:Double = .nan,
                temp:Double = .nan,thermal:ProcessInfo.ThermalState = .nominal) -> DiagnosticSample {
        DiagnosticSample(processes:ProcessFrame(time:time,listed:10,records:records),
                         cpu:cpu,temperature:temp,fan:.nan,thermal:thermal)
    }
    let secret = "Test Browser Chrome"
    func row(_ ticks:UInt64) -> [pid_t:Counter] {
        [934621:Counter(name:secret,start:11,cpu:ticks),
         934622:Counter(name:secret,start:11,cpu:ticks/2),
         934623:Counter(name:"Idle",start:1,cpu:0)]
    }
    let frames = [sample(0,row(0),temp:70),sample(100,row(100),cpu:20,temp:74),
                  sample(300,row(300),cpu:40,temp:92,thermal:.serious),sample(400,row(400),cpu:20,temp:80)]
    let r = DiagnosticReport(frames)!
    precondition(r.groups.count == 1 && r.groups[0].count == 2)
    precondition(r.groups[0].sustained && r.groups[0].average == 150 && r.groups[0].leadingPID == 934621)
    precondition(r.cpu == 30 && r.peakHeat.thermal == .serious && r.temperature == "70° → 80°C")
    precondition(r.coverage == "3/10" && r.heatNote.contains("Elevated"))
    precondition(r.text(hidden:false).contains("92°C") && r.text(hidden:false).contains("browsing"))
    for language in [Language.english,.chinese] {
        Language.current = language
        let hidden = r.text(hidden:true), visible = r.text(hidden:false)
        precondition(visible.contains(secret) && !hidden.contains(secret))
        precondition(!hidden.contains("browsing") && !hidden.contains("标签页"))
        precondition(!visible.contains("934621") && !hidden.contains("934621"))
        precondition(hidden.contains("150.0%") && hidden.contains("×2"))
    }
    Language.current = .english
    func one(_ ticks:UInt64,_ id:UInt64 = 42) -> [pid_t:Counter] {
        [41:Counter(name:"Demo",start:id,cpu:ticks)]
    }
    let spike = DiagnosticReport([sample(0,one(0)),sample(100,one(0)),sample(200,one(100)),sample(300,one(105))])!
    precondition(!spike.groups[0].sustained && spike.finding(hidden:false).contains("intermittent"))
    let reuse = DiagnosticReport([sample(0,one(0)),sample(100,one(9_000,50)),
                                  sample(200,one(9_090,50)),sample(300,one(1,50))])!
    precondition(reuse.groups[0].values == [nil,90,nil] && reuse.groups[0].average == 30)
    precondition(reuse.finding(hidden:false).contains("missing"))
    let recycled = DiagnosticReport([sample(0,one(0)),sample(100,one(200)),
                                      sample(200,one(0,91)),sample(300,one(10,91))])!
    precondition(recycled.groups[0].count == 2 && recycled.groups[0].average == 70)
    precondition(recycled.groups[0].leadingPID == nil && recycled.groups[0].incomplete)
    let ended = DiagnosticReport([sample(0,row(0)),sample(100,row(100)),
                                 sample(200,[934622:row(100)[934622]!]),sample(300,[934622:row(100)[934622]!])])!
    precondition(ended.groups[0].leadingPID == nil && ended.groups[0].incomplete)
    precondition(ended.finding(hidden:true).contains("missing") && ended.text(hidden:true).contains("(partial)"))
    let partial = DiagnosticReport([sample(0,[:]),sample(100,[:],temp:81),
                                   sample(200,[:],temp:95),sample(300,[:])])!
    precondition(partial.temperature == "Peak 95°C" && partial.heatNote.contains("missing"))
    let quiet = DiagnosticReport((0...3).map{sample(UInt64($0),one(0))})!
    precondition(quiet.groups.isEmpty && quiet.matched)
    let missing = DiagnosticReport((0...3).map{sample(UInt64($0),[:])})!
    precondition(missing.groups.isEmpty && missing.temperature == "—" && missing.cpu.isNaN && !missing.matched)
    precondition(!missing.text(hidden:false).lowercased().contains("nan"))
    // Eight 5%-of-one-core tasks per CPU account for 40% of the whole Mac.
    // Dropping any groups outside the top five would create a false warning.
    func coverage(_ host:Double, incomplete:Bool = false) -> DiagnosticReport {
        let count = 8*ProcessInfo.processInfo.activeProcessorCount
        let frames = (0...3).map { i -> DiagnosticSample in
            var rows = [pid_t:Counter]()
            for p in 1...count {
                rows[pid_t(p)] = Counter(name:"Job \(p)",start:1,cpu:UInt64(i*5))
            }
            return sample(UInt64(i*100),rows,cpu:incomplete && i == 2 ? .nan : host)
        }
        return DiagnosticReport(frames)!
    }
    let full = coverage(40)
    precondition(full.groups.count == 5 && full.comparableCPU == 40 && full.coverageWarning == nil)
    precondition(coverage(51).coverageWarning == nil && coverage(80,incomplete:true).coverageWarning == nil)
    let gap = coverage(80)
    precondition(gap.coverageWarning?.contains("40.0%") == true)
    precondition(gap.finding(hidden:false).contains("Activity Monitor"))
    precondition(gap.text(hidden:true).components(separatedBy:"Activity Monitor").count == 2)
    precondition(!gap.text(hidden:true).contains("Job ") && missing.coverageWarning == nil)
    precondition(DiagnosticReport([]) == nil && DiagnosticReport(Array(repeating:frames[0],count:4)) == nil)
    precondition(DiagnosticReport.safeName("/Users/a/Tool\n|x\u{202E}x") == "Tool x x")
    print("CPU attribution, thermal, missing data and privacy checks passed")
}
