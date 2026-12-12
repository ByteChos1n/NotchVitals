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
        let expected = chipDisplayName(CommandLine.arguments[1])
        precondition(chipName == expected)
        precondition(appUsage(reset:true).hasPrefix(expected + "  ·  "))
        print("Chip name tests passed. Host: " + chipName)
    }
}
