import Foundation

@main
struct ChipNameTests {
    static func main() {
        for model in ["M1", "M2 Pro", "M3 Max", "M4", "M4 Pro", "M5 Max"] {
            precondition(chipDisplayName(" Apple " + model + "\n") == model)
            precondition(chipDisplayName(model) == model)
        }
        precondition(chipDisplayName(nil) == "Mac")
        precondition(chipDisplayName("   ") == "Mac")
        precondition(chipDisplayName("Apple") == "Mac")
        checkDiagnosis()
        let expected = chipDisplayName(CommandLine.arguments[1])
        precondition(chipName == expected)
        let initial = appUsage(reset:true)
        precondition(initial.cpu == "—" && (initial.memory.hasSuffix(" MB") || initial.memory == "—"))
        precondition(Language.resolve(["zh-Hans-SG","en"]) == .chinese)
        precondition(Language.resolve(["en-GB","zh-Hans"]) == .english)
        precondition(Language.resolve(["fr"]) == .english)
        Language.current = .english
        precondition(Metric.network.names.0 == "Network Speed")
        let english = presets.map { $0.1 }
        Language.current = .chinese
        precondition(Metric.network.names.0 == "网络速度")
        precondition(english == presets.map { $0.1 })
        print("Chip and locale checks passed for " + chipName)
    }
}
