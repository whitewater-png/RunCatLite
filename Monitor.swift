//
//  Monitor.swift — メニューに出すシステム情報（ストレージ / メモリ / バッテリー / GPU）
//
//  値の取得は読み取り専用。ネットワークも特権も使わない。
//  値が取れない環境では「取得できません」を返し、アプリは落とさない。
//

import Darwin
import Foundation
import IOKit
import IOKit.ps

enum Monitor {
    // MARK: - メモリ

    static func memoryUsage() -> (used: Int64, total: Int64)? {
        let total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, total > 0 else { return nil }

        let pageSize = UInt64(vm_page_size)
        // 目安: 内部ページ（パージ可能分を除く）+ ワイヤード + 圧縮。
        // Activity Monitor の「使用済みメモリ」とは定義が異なるため、値は完全一致しない。
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = min(UInt64(stats.purgeable_count), internalPages)
        let used = (internalPages - purgeable + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * pageSize
        return (Int64(used), Int64(total))
    }

    static func memoryLine() -> String {
        guard let usage = memoryUsage() else { return "メモリ: 取得できません" }

        let percent = usage.total > 0
            ? Int((Double(usage.used) / Double(usage.total) * 100).rounded())
            : 0

        var parts = ["メモリ: \(memoryBytes(usage.used)) / \(memoryBytes(usage.total))（使用 \(percent)%）"]
        if let swap = swapUsedBytes(), swap > 0 {
            parts.append("スワップ \(memoryBytes(swap))")
        }
        return parts.joined(separator: "・")
    }

    private static func swapUsedBytes() -> Int64? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return Int64(usage.xsu_used)
    }

    // MARK: - ストレージ

    static func storageLine() -> String {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]),
        let totalCapacity = values.volumeTotalCapacity,
        let freeCapacity = values.volumeAvailableCapacityForImportantUsage else {
            return "ストレージ: 取得できません"
        }
        let total = Int64(totalCapacity)
        let free = Int64(freeCapacity)
        let used = max(0, total - free)
        let percent = total > 0 ? Int((Double(used) / Double(total) * 100).rounded()) : 0
        return "ストレージ: \(bytes(free)) 空き / \(bytes(total))（使用 \(percent)%）"
    }

    // MARK: - バッテリー

    static func batteryLine() -> String {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !sources.isEmpty else {
            return "バッテリー: なし（AC電源）"
        }
        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else { continue }
            // UPS などの外部電源をバッテリーとして表示しない
            guard (info[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let current = info[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = info[kIOPSMaxCapacityKey] as? Int ?? 100
            let percent = maximum > 0 ? current * 100 / maximum : 0
            let onAC = (info[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let charging = info[kIOPSIsChargingKey] as? Bool ?? false
            let charged = info[kIOPSIsChargedKey] as? Bool ?? false

            var parts = ["\(percent)%"]
            if charged {
                parts.append("充電完了")
            } else if charging {
                parts.append("充電中")
            } else if onAC {
                parts.append("AC電源")
            } else {
                parts.append("放電中")
            }
            if !onAC, let minutes = info[kIOPSTimeToEmptyKey] as? Int, minutes > 0, minutes < 65535 {
                parts.append("残り \(minutes / 60)時間\(minutes % 60)分")
            }
            if let cycle = cycleCount() {
                parts.append("サイクル \(cycle)")
            }
            return "バッテリー: " + parts.joined(separator: "・")
        }
        return "バッテリー: なし（内蔵バッテリーが見つかりません）"
    }

    /// サイクル数は IOPS の公開辞書に無いため IORegistry から読む（読み取りのみ）
    private static func cycleCount() -> Int? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let property = IORegistryEntryCreateCFProperty(
            service, "CycleCount" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? Int
        return property
    }

    // MARK: - GPU

    static func gpuLine() -> String {
        guard let stats = gpuStatistics() else {
            return "GPU: 取得できません"
        }
        var parts = [stats.name, "使用率 \(stats.utilization)%"]
        // 統合メモリなので VRAM は無い。「使用中」と「確保済み」を分けて出す
        if let used = stats.memoryBytes {
            if let allocated = stats.allocatedBytes, allocated > used {
                parts.append("メモリ \(gpuGB(used)) / \(gpuGB(allocated))（使用中 / 確保）")
            } else {
                parts.append("メモリ \(gpuGB(used))（使用中）")
            }
        }
        return "GPU: " + parts.joined(separator: "・")
    }

    private struct GPUStats {
        var name: String
        var utilization: Int
        var memoryBytes: Int64?
        var allocatedBytes: Int64?
    }

    /// IOAccelerator の PerformanceStatistics から読む（root 不要・読み取りのみ）
    private static func gpuStatistics() -> GPUStats? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var best: GPUStats?
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            guard let statistics = IORegistryEntryCreateCFProperty(
                service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? [String: Any] else { continue }

            guard let utilization = statistics["Device Utilization %"] as? Int else { continue }
            let name = (IORegistryEntryCreateCFProperty(
                service, "model" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue() as? String) ?? "GPU"
            let memory = (statistics["In use system memory"] as? NSNumber)?.int64Value
            let allocated = (statistics["Alloc system memory"] as? NSNumber)?.int64Value
            if best == nil || utilization > (best?.utilization ?? 0) {
                best = GPUStats(name: name, utilization: utilization,
                                memoryBytes: memory, allocatedBytes: allocated)
            }
        }
        return best
    }

    // MARK: - Helpers

    private static func bytes(_ value: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        return formatter.string(fromByteCount: value)
    }

    /// GPU メモリは 1024 基準・小数1桁で十分（MB 単位の精度は要らない）
    private static func gpuGB(_ value: Int64) -> String {
        String(format: "%.1f GB", Double(value) / 1_073_741_824)
    }

    /// メモリは 1024 基準で表示する（macOS の「36 GB」表記と一致させる）
    private static func memoryBytes(_ value: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .memory
        formatter.includesUnit = true
        return formatter.string(fromByteCount: value)
    }

    /// `RunCatLite --print-info` で値を確認するための一括取得
    static func allLines() -> [String] {
        [storageLine(), memoryLine(), batteryLine(), gpuLine()]
    }
}
