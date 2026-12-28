import Foundation
import Domain

/// Only stdout from the wrapper can confirm an operation. Human-readable
/// logs may be truncated, translated or interleaved with stderr.
struct ApplyOutcome {
    enum Status: String {
        case completed = "OK"
        case failed = "FAILED"
        case manual = "MANUAL"
    }

    private(set) var steps: [String: Status]

    init?(stdout: String, expected: Set<String>) {
        var statuses: [String: Status] = [:]
        var summary: String?
        for line in stdout.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("OPSEK_MODULE ") {
                let fields = line.split(separator: " ")
                guard summary == nil, fields.count == 3,
                      let status = Status(rawValue: String(fields[2])) else { return nil }
                let id = String(fields[1])
                guard expected.contains(id), statuses[id] == nil else { return nil }
                statuses[id] = status
            } else if line.hasPrefix("OPSEK_APPLY_") {
                guard summary == nil else { return nil }
                summary = String(line)
            }
        }
        let failures = statuses.values.filter { $0 == .failed }.count
        let expectedSummary = failures == 0 ? "OPSEK_APPLY_OK" : "OPSEK_APPLY_FAILED failures=\(failures)"
        guard summary == expectedSummary, statuses.count == expected.count else { return nil }
        steps = statuses
    }

    var completed: Set<String> { Set(steps.compactMap { $1 == .completed ? $0 : nil }) }

    mutating func invalidate(_ ids: Set<String>) {
        for id in completed.intersection(ids) { steps[id] = .failed }
    }
}
