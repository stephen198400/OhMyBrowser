import Foundation

/// Minimal macOS VM memory pressure levels used by TabSleepPolicy.
public enum MemoryPressure: String, Codable, Equatable, Sendable {
    case normal, warning, critical, unknown

    public var isShort: Bool { self == .warning || self == .critical }

    public static func from(level: Int32?) -> MemoryPressure {
        switch level {
        case 1: return .normal
        case 2: return .warning
        case 4: return .critical
        default: return .unknown
        }
    }
}
