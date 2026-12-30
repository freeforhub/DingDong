import Foundation

public struct Quota: Codable, Sendable {
    public let used: Int
    public let reset: Date?
    public let weekly: Int?
    public var allowed: Bool? = nil
    public var available: Bool { allowed != false && used < 100 && (weekly ?? 0) < 100 }
}

public protocol Harness: Sendable {
    var name: String { get }
    func read() throws -> Quota
    func cached() -> Quota?
    @discardableResult func send(_ message: String) throws -> Reply
}

public struct Schedule: Codable {
    public var enabled = false
    public var automatic = true
    public var times = [540]
    public var message = "叮咚鸡"
    public private(set) var boundary: Date?
    public private(set) var lastAttempt: Date?
    public private(set) var lastSlot: Date?
    private var enabledAt = Date()
    public init() {}

    public mutating func restart(at now: Date) {
        boundary = nil
        enabledAt = now
    }

    public func next(_ now: Date, calendar: Calendar = .current) -> Date? {
        if automatic { return boundary }
        return times.compactMap {
            calendar.nextDate(
                after: now, matching: DateComponents(hour: $0 / 60, minute: $0 % 60),
                matchingPolicy: .nextTime)
        }.min()
    }

    public mutating func claim(
        _ now: Date, quota: Quota?, manual: Bool = false,
        calendar: Calendar = .current
    ) -> Bool {
        if !manual {
            guard enabled, now >= enabledAt else { return false }
            if automatic {
                guard let q = quota else { return false }
                if q.used > 0 {
                    if let date = q.reset, date > now { boundary = date }
                    return false
                }
                // A fresh account may have no countdown until the first message.
                if let date = boundary, now < date { return false }
                guard q.available else { return false }
                if let lastAttempt, now.timeIntervalSince(lastAttempt) < 5 * 3600 { return false }
            } else {
                guard let slot = next(now.addingTimeInterval(-601), calendar: calendar),
                    slot <= now, slot >= enabledAt, slot > (lastSlot ?? .distantPast)
                else { return false }
                lastSlot = slot
                guard quota?.available != false else { return false }
            }
            if let lastAttempt, now.timeIntervalSince(lastAttempt) < 60 { return false }
        }
        lastAttempt = now
        if automatic { boundary = nil }
        return true
    }
}
