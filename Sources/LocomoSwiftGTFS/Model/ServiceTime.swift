//
//  ServiceTime.swift
//  LocomoSwift
//

import Foundation

/// A time in a service day, such as `08:05:00`.
///
/// Times past midnight that belong to the service of the day before go beyond
/// 24 hours: 1:30 AM on last night's train is `25:30:00`. A service time is
/// therefore not a date. Combine it with the day of the trip to get one:
///
/// ```swift
/// let departure = stopTime.departure?.date(on: day, in: agency.timeZone)
/// ```
public struct ServiceTime: Hashable, Comparable, Sendable {
    private var storage: Int32

    /// Seconds since the start of the service day.
    public var seconds: Int { Int(storage) }

    /// The hour, which is 24 or more past midnight.
    public var hour: Int { seconds / 3600 }
    public var minute: Int { seconds / 60 % 60 }
    public var second: Int { seconds % 60 }

    /// Creates a time from the seconds since the start of the service day.
    ///
    /// Values out of range are brought back to the nearest valid one.
    public init(seconds: Int) {
        storage = Int32(clamping: max(seconds, 0))
    }

    public init(hour: Int, minute: Int, second: Int = 0) {
        self.init(seconds: hour * 3600 + minute * 60 + second)
    }

    /// The moment this time refers to, for a trip that runs on `day`.
    ///
    /// GTFS counts from noon minus 12 hours, which is midnight except on the
    /// days when the clocks change.
    ///
    /// To convert many times on the same day, call
    /// ``ServiceDate/start(in:)`` once and add ``seconds`` to it.
    public func date(on day: ServiceDate, in timeZone: TimeZone) -> Date {
        day.start(in: timeZone).addingTimeInterval(TimeInterval(seconds))
    }

    public static func < (lhs: ServiceTime, rhs: ServiceTime) -> Bool {
        lhs.storage < rhs.storage
    }
}

// MARK: - Text

extension ServiceTime: LosslessStringConvertible {
    /// Reads a GTFS time, `H:MM:SS` or `HH:MM:SS`.
    public init?(_ description: String) {
        self.init(utf8: description.utf8)
    }

    /// Unpadded minutes and seconds are tolerated, as some producers omit the
    /// leading zero.
    init?(utf8 bytes: some Sequence<UInt8>) {
        var total = 0, value = 0, digits = 0, colons = 0
        var hasEnded = false
        for byte in bytes {
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"):
                digits += 1
                guard !hasEnded, digits <= (colons == 0 ? 3 : 2) else { return nil }
                value = value * 10 + Int(byte - UInt8(ascii: "0"))
            case UInt8(ascii: ":"):
                guard !hasEnded, digits > 0, colons < 2, colons == 0 || value < 60 else { return nil }
                total = (total + value) * 60
                colons += 1
                value = 0
                digits = 0
            case UInt8(ascii: " "), UInt8(ascii: "\t"):
                hasEnded = digits > 0 || colons > 0 // Leading spaces are skipped.
            default:
                return nil
            }
        }
        guard colons == 2, digits > 0, value < 60 else { return nil }
        self.init(seconds: total + value)
    }

    /// The time as written in GTFS: `08:05:00`, `25:30:00`.
    public var description: String {
        [hour, minute, second].map { $0 < 10 ? "0\($0)" : "\($0)" }.joined(separator: ":")
    }
}

extension ServiceTime: Codable {
    /// Reads a GTFS time, such as `"25:30:00"`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let time = ServiceTime(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a time such as 08:05:00")
        }
        self = time
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
