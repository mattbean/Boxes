import Foundation

/// A deliberately tiny test runner: no frameworks, so it runs wherever the app builds.
@main
struct Checks {
    static func main() {
        let all = storeChecks + labelChecks
        var failed = 0
        for (name, check) in all {
            Expectation.failures = []
            do {
                try check()
            } catch {
                Expectation.failures.append("threw \(error)")
            }
            if Expectation.failures.isEmpty {
                print("✓ \(name)")
            } else {
                failed += 1
                print("✗ \(name)")
                Expectation.failures.forEach { print("    \($0)") }
            }
        }
        print(failed == 0 ? "\nAll \(all.count) checks passed." : "\n\(failed) of \(all.count) checks failed.")
        exit(failed == 0 ? 0 : 1)
    }
}

typealias Check = (String, () throws -> Void)

enum Expectation {
    static var failures: [String] = []
}

func expect(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String = "", line: Int = #line) {
    if !condition() {
        Expectation.failures.append("line \(line): \(message())")
    }
}

struct Missing: Error, CustomStringConvertible {
    var line: Int
    var description: String { "nil at line \(line)" }
}

func require<T>(_ value: T?, line: Int = #line) throws -> T {
    guard let value else { throw Missing(line: line) }
    return value
}
