import Foundation
import IOKit.ps

enum Metric: String, CaseIterable {
    case temp, cpu, fan, fan1, fan2, ram, used, swap, network, battery, battTemp

    var names: (String, String) {
        switch self {
        case .temp: return ("CPU 均温", "CPU")
        case .cpu: return ("CPU 使用率", "CPU")
        case .fan: return ("风扇最高转速", "RPM")
        case .fan1: return ("风扇 1", "F1")
        case .fan2: return ("风扇 2", "F2")
        case .ram: return ("内存占用率", "RAM")
        case .used: return ("已用内存", "RAM")
        case .swap: return ("已用交换空间", "SWAP")
        case .network: return ("网络速度", "↑↓")
        case .battery: return ("电池电量", "BAT")
        case .battTemp: return ("电池温度", "BAT")
        }
    }

}

enum Reading: Equatable {
    case value(String,String)
    case rates(Rate,Rate)
}

struct Rate: Equatable {
    let digits, unit: String
    static let missing = Rate(digits:"—",unit:"")
    static func make(_ value:Double) -> Rate {
        guard value.isFinite && value >= 0 else { return .missing }
        var speed = value, scale = 0
        while speed >= 999.5 && scale < 3 { speed /= 1000; scale += 1 }
        let digits = scale > 0 && speed < 9.95 ? String(format:"%.1f",speed) : String(Int(speed.rounded()))
        return Rate(digits:digits,unit:["B/s","KB/s","MB/s","GB/s"][scale])
    }
}

let presets: [(String,[Metric])] = [
    ("默认指标", [.temp,.fan,.temp,.cpu,.fan1,.fan2]),
    ("内存与网速", [.ram,.network,.cpu,.ram,.used,.network]),
    ("温度与网速", [.temp,.network,.temp,.cpu,.fan,.network]),
    ("电池与温度", [.battery,.temp,.battery,.battTemp,.temp,.fan])
]
let positions = ["刘海左侧","刘海右侧","下方 1","下方 2","下方 3","下方 4"]
func loadSlots(_ defaults:UserDefaults) -> [Metric] {
    let saved = defaults.stringArray(forKey:"slots") ?? []
    let migrated = saved.map { $0 == "up" || $0 == "down" ? "network" : $0 }
    let valid = migrated.compactMap(Metric.init(rawValue:))
    guard saved.count == positions.count, valid.count == positions.count else { return presets[0].1 }
    if migrated != saved { defaults.set(migrated,forKey:"slots") }
    return valid
}

struct Traffic {
    mutating func read() -> Reading {
        var rx = 0.0, tx = 0.0
        let id = networkTotals(&rx,&tx)
        let now = ProcessInfo.processInfo.systemUptime
        guard let (down,up) = update(id,now,rx,tx) else { return .rates(.missing,.missing) }
        return .rates(.make(up),.make(down))
    }
    var last: (id:Int32, time:Double, rx:Double, tx:Double)?
    mutating func update(_ id:Int32, _ now:Double, _ rx:Double, _ tx:Double) -> (Double,Double)? {
        defer { last = (id,now,rx,tx) }
        guard let p = last, id != 0, id == p.id, now > p.time,
              rx >= p.rx, tx >= p.tx else { return nil }
        return ((rx-p.rx)/(now-p.time),(tx-p.tx)/(now-p.time))
    }
}

// A snapshot lives for one timer tick. Swift only reads requested sensors, once each.
struct Snapshot {
    var resetCPU: Bool
    var rates: Reading
    lazy var temp: Double = {
        var sum = 0.0, count = 0.0
        for i:UInt32 in 0..<18 {
            let t = sensor(i)
            if t > 0 && t < 140 { sum += t; count += 1 }
        }
        return count > 0 ? sum/count : .nan
    }()
    lazy var cpu = cpuUsage(resetCPU ? 1 : 0)
    lazy var fan1 = sensor(18)
    lazy var fan2 = sensor(19)
    lazy var used = memoryUsed()
    lazy var swap = swapUsed()
    lazy var battery = batteryLevel()
    lazy var battTemp = sensor(20)

    mutating func read(_ key:Metric, compact:Bool) -> Reading {
        let title = compact ? key.names.1 : key.names.0
        func value(_ n:Double, _ suffix:String, title label:String? = nil) -> Reading {
            .value(label ?? title, n.isFinite && n >= 0 ? String(Int(n.rounded()))+suffix : "—")
        }
        switch key {
        case .network: return rates
        case .cpu: return value(cpu,"%")
        case .battery: return value(battery,"%")
        case .temp,.battTemp: return value(key == .temp ? temp : battTemp,compact ? "°" : "°C")
        case .ram: return value(used*100/Double(ProcessInfo.processInfo.physicalMemory),"%")
        case .used,.swap:
            let gb = (key == .used ? used : swap)/1073741824
            let text = gb.isFinite && gb >= 0 ? String(format:"%.1f",gb)+(compact ? "" : "G") : "—"
            return .value(compact ? title+" G" : title,text)
        case .fan,.fan1,.fan2:
            func valid(_ speed:Double) -> Double { (0..<10000).contains(speed) ? speed : .nan }
            let speed = key == .fan ? fmax(valid(fan1),valid(fan2)) : valid(key == .fan1 ? fan1 : fan2)
            return value(speed,"",title:compact ? title : (key == .fan ? "最高" : title)+" RPM")
        }
    }
}

func batteryLevel() -> Double {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return .nan }
    for source in list {
        guard let d = IOPSGetPowerSourceDescription(info,source)?.takeUnretainedValue() as? [String:Any],
              d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let n = d[kIOPSCurrentCapacityKey] as? Double, let max = d[kIOPSMaxCapacityKey] as? Double,
              max > 0 else { continue }
        return 100*n/max
    }
    return .nan
}

func chipDisplayName(_ brand:String?) -> String {
    var name = brand?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
    if name.hasPrefix("Apple ") { name.removeFirst("Apple ".count) }
    return name.isEmpty || name == "Apple" ? "Mac" : name
}

// Query once per process, on the machine running the app.
let chipName: String = {
    var name = [CChar](repeating:0,count:128)
    var size = name.count
    let status = sysctlbyname("machdep.cpu.brand_string",&name,&size,nil,0)
    guard status == 0, size > 0, size <= name.count else { return chipDisplayName(nil) }
    name[name.count-1] = 0
    return chipDisplayName(String(validatingCString:name))
}()

func appUsage(reset:Bool) -> String {
    var mb = Double.nan
    let cpu = processUsage(reset ? 1 : 0, &mb)
    let percent = cpu.isFinite ? String(format:"%.2f%%",cpu) : "—"
    let memory = mb.isFinite ? String(format:"%.0f MB",mb) : "—"
    return "\(chipName)  ·  本应用  CPU \(percent)   内存 \(memory)"
}
