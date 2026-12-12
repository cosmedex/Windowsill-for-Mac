import Darwin
import Foundation

/// Windowsill's own CPU use, as a percentage of one core, sampled between calls. For the debug
/// overlay only; Activity Monitor remains the reference.
struct CPUUsage {
    private var lastCPUSeconds: Double = Self.processCPUSeconds()
    private var lastWallTime: Double = ProcessInfo.processInfo.systemUptime
    private(set) var percent: Double = 0

    mutating func sample() {
        let cpu = Self.processCPUSeconds()
        let wall = ProcessInfo.processInfo.systemUptime
        let elapsed = wall - lastWallTime
        guard elapsed > 0.25 else { return }
        percent = max(0, (cpu - lastCPUSeconds) / elapsed * 100)
        lastCPUSeconds = cpu
        lastWallTime = wall
    }

    static func processCPUSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }
}
