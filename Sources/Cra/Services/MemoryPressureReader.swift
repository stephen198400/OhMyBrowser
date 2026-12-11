import Darwin
import Foundation

enum MemoryPressureReader {
    static func current() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let ok = sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0
        return MemoryPressure.from(level: ok ? level : nil)
    }
}
