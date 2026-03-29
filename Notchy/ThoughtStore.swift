import Foundation
import AppKit
import SwiftUI
import Darwin

// MARK: - MemoryMonitor (replaces ThoughtStore)

@Observable
class MemoryMonitor {
    static let shared = MemoryMonitor()

    var lotState: LotState = .empty
    var placedCars: [PlacedCar] = []
    var towingAppIDs: Set<String> = []
    var screenshotMode: Bool = false
    private var timer: Timer?
    private let layout: LotLayout

    // Persistent spot assignments: appID -> set of spot indices
    private var spotAssignments: [String: Set<Int>] = [:]
    // Color assignments: appID -> (color, rank)
    private var colorAssignments: [String: Color] = [:]
    private var nextColorRank: Int = 0

    struct AppMemory: Identifiable, Equatable {
        let id: String              // bundleIdentifier or process name
        let name: String
        let icon: NSImage?
        let pids: [pid_t]
        var memoryBytes: UInt64
        var isSystem: Bool

        static func == (lhs: AppMemory, rhs: AppMemory) -> Bool {
            lhs.id == rhs.id && lhs.memoryBytes == rhs.memoryBytes
        }
    }

    struct LotState: Equatable {
        let totalRAM: UInt64
        let bytesPerSpot: UInt64
        var apps: [AppMemory]
        var totalUsed: UInt64

        static let empty = LotState(
            totalRAM: ProcessInfo.processInfo.physicalMemory,
            bytesPerSpot: ProcessInfo.processInfo.physicalMemory / 32,
            apps: [],
            totalUsed: 0
        )

        var usedSpots: Int {
            apps.reduce(0) { total, app in
                total + max(1, Int(ceil(Double(app.memoryBytes) / Double(bytesPerSpot))))
            }
        }
    }

    init() {
        layout = LotLayout.loadFromBundle()
    }

    func startPolling() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func stopPolling() { timer?.invalidate(); timer = nil }

    func refresh() {
        let totalRAM = ProcessInfo.processInfo.physicalMemory
        let bytesPerSpot = totalRAM / 32

        // Get running GUI apps
        let runningApps = NSWorkspace.shared.runningApplications
        var appMemoryMap: [String: (name: String, icon: NSImage?, pids: [pid_t], bytes: UInt64, isSystem: Bool)] = [:]

        // Get all PIDs and their memory
        let pidCount = proc_listallpids(nil, 0)
        guard pidCount > 0 else { return }
        var allPids = [pid_t](repeating: 0, count: Int(pidCount))
        proc_listallpids(&allPids, Int32(pidCount) * Int32(MemoryLayout<pid_t>.size))

        // Build a PID -> running app map
        var pidToApp: [pid_t: NSRunningApplication] = [:]
        for app in runningApps {
            pidToApp[app.processIdentifier] = app
        }

        // Read memory for each PID and group by app
        let currentUID = getuid()
        for pid in allPids where pid > 0 {
            let mem = memoryForPID(pid)
            guard mem > 0 else { continue }

            // Try to match to a running app
            if let app = pidToApp[pid], let bundleID = app.bundleIdentifier {
                let name = app.localizedName ?? bundleID
                let icon = app.icon
                if var existing = appMemoryMap[bundleID] {
                    existing.pids.append(pid)
                    existing.bytes += mem
                    appMemoryMap[bundleID] = existing
                } else {
                    let isSys = app.activationPolicy == .prohibited
                    appMemoryMap[bundleID] = (name: name, icon: icon, pids: [pid], bytes: mem, isSystem: isSys)
                }
            } else {
                // Check if this PID belongs to a known app via bundle prefix matching
                var matched = false
                for app in runningApps {
                    guard let bundleID = app.bundleIdentifier else { continue }
                    // Try to get the process name to match helpers
                    var pathBuffer = [CChar](repeating: 0, count: 4096)
                    proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
                    let path = String(cString: pathBuffer)
                    if path.contains(bundleID.replacingOccurrences(of: ".", with: "/")) ||
                       path.contains(app.localizedName ?? "NOMATCH") {
                        if var existing = appMemoryMap[bundleID] {
                            existing.pids.append(pid)
                            existing.bytes += mem
                            appMemoryMap[bundleID] = existing
                        }
                        matched = true
                        break
                    }
                }

                if !matched {
                    // Non-app process — check if significant enough
                    var pathBuffer = [CChar](repeating: 0, count: 4096)
                    proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
                    let path = String(cString: pathBuffer)
                    let processName = (path as NSString).lastPathComponent
                    guard !processName.isEmpty else { continue }

                    // Check if owned by current user
                    var info = proc_bsdinfo()
                    let infoSize = MemoryLayout<proc_bsdinfo>.size
                    let result = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(infoSize))
                    let isSystem = result != infoSize || info.pbi_uid != currentUID

                    let key = "sys.\(processName)"
                    if var existing = appMemoryMap[key] {
                        existing.pids.append(pid)
                        existing.bytes += mem
                        appMemoryMap[key] = existing
                    } else {
                        if mem > bytesPerSpot / 4 {  // Only show if > 0.25 spots
                            appMemoryMap[key] = (name: processName, icon: nil, pids: [pid], bytes: mem, isSystem: isSystem)
                        }
                    }
                }
            }
        }

        // Convert to AppMemory array, sorted by memory descending
        var apps = appMemoryMap.map { (key, val) in
            AppMemory(id: key, name: val.name, icon: val.icon, pids: val.pids, memoryBytes: val.bytes, isSystem: val.isSystem)
        }
        .sorted { $0.memoryBytes > $1.memoryBytes }

        // Limit to apps that will fit in 32 spots
        var spotsUsed = 0
        var fittingApps: [AppMemory] = []
        for app in apps {
            let needed = max(1, Int(ceil(Double(app.memoryBytes) / Double(bytesPerSpot))))
            if spotsUsed + needed <= 32 {
                fittingApps.append(app)
                spotsUsed += needed
            } else if spotsUsed < 32 {
                // Give remaining spots
                let remaining = 32 - spotsUsed
                var trimmed = app
                trimmed.memoryBytes = UInt64(remaining) * bytesPerSpot
                fittingApps.append(trimmed)
                spotsUsed = 32
                break
            }
        }

        let totalUsed = fittingApps.reduce(0 as UInt64) { $0 + $1.memoryBytes }

        var finalApps = fittingApps
        if screenshotMode {
            finalApps = screenshotApps(bytesPerSpot: bytesPerSpot)
        }

        let finalUsed = finalApps.reduce(0 as UInt64) { $0 + $1.memoryBytes }
        let newState = LotState(totalRAM: totalRAM, bytesPerSpot: bytesPerSpot, apps: finalApps, totalUsed: finalUsed)
        let newCars = layoutFleet(state: newState, layout: layout)

        lotState = newState
        placedCars = newCars
    }

    /// Hardcoded app list for screenshot mode: ~21 cars, leaving ~11 spots empty
    private func screenshotApps(bytesPerSpot: UInt64) -> [AppMemory] {
        [
            AppMemory(id: "com.google.Chrome", name: "Chrome", icon: nil, pids: [], memoryBytes: bytesPerSpot * 5, isSystem: false),
            AppMemory(id: "com.apple.Safari", name: "Safari", icon: nil, pids: [], memoryBytes: bytesPerSpot * 3, isSystem: false),
            AppMemory(id: "com.microsoft.VSCode", name: "VS Code", icon: nil, pids: [], memoryBytes: bytesPerSpot * 3, isSystem: false),
            AppMemory(id: "com.spotify.client", name: "Spotify", icon: nil, pids: [], memoryBytes: bytesPerSpot * 2, isSystem: false),
            AppMemory(id: "com.apple.dt.Xcode", name: "Xcode", icon: nil, pids: [], memoryBytes: bytesPerSpot * 4, isSystem: false),
            AppMemory(id: "com.tinyspeck.slackmacgap", name: "Slack", icon: nil, pids: [], memoryBytes: bytesPerSpot * 2, isSystem: false),
            AppMemory(id: "sys.kernel_task", name: "kernel_task", icon: nil, pids: [], memoryBytes: bytesPerSpot * 2, isSystem: true),
        ]
    }

    func tow(app: AppMemory) {
        let appID = app.id

        // Step 1: Mark cars as towing WITH animation so .transition plays
        towingAppIDs.insert(appID)
        withAnimation(.easeInOut(duration: 0.6)) {
            placedCars.removeAll { $0.appID == appID }
        }

        // Step 2: Remove from spot assignments so spots free up
        spotAssignments.removeValue(forKey: appID)
        colorAssignments.removeValue(forKey: appID)

        // Step 3: After animation, kill the processes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            for pid in app.pids {
                kill(pid, SIGTERM)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                for pid in app.pids {
                    kill(pid, SIGKILL)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.towingAppIDs.remove(appID)
                self?.refresh()
            }
        }
    }

    // MARK: - Memory Reading

    private func memoryForPID(_ pid: pid_t) -> UInt64 {
        var info = proc_taskinfo()
        let size = MemoryLayout<proc_taskinfo>.size
        let result = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, Int32(size))
        guard result == size else { return 0 }
        return info.pti_resident_size
    }

    // MARK: - Fleet Layout (persistent spot assignments)

    private func layoutFleet(state: LotState, layout: LotLayout) -> [PlacedCar] {
        let allSpotIndices = Set(layout.allSpots.map(\.index))

        // Remove assignments for apps that no longer exist
        let currentAppIDs = Set(state.apps.map(\.id))
        for appID in spotAssignments.keys {
            if !currentAppIDs.contains(appID) {
                spotAssignments.removeValue(forKey: appID)
                colorAssignments.removeValue(forKey: appID)
            }
        }

        // All currently taken spots
        var takenSpots: Set<Int> = []
        for spots in spotAssignments.values {
            takenSpots.formUnion(spots)
        }

        // Process each app: grow or shrink its fleet in place
        for app in state.apps {
            let carsNeeded = max(1, Int(ceil(Double(app.memoryBytes) / Double(state.bytesPerSpot))))
            var currentSpots = spotAssignments[app.id] ?? []

            // Assign a persistent color if new app
            if colorAssignments[app.id] == nil {
                if app.isSystem {
                    colorAssignments[app.id] = AppColors.systemColor
                } else {
                    let rank = nextColorRank % AppColors.palette.count
                    colorAssignments[app.id] = AppColors.palette[rank]
                    nextColorRank += 1
                }
            }

            if currentSpots.count < carsNeeded {
                // Need more spots — find closest empty ones
                let needed = carsNeeded - currentSpots.count
                let freeSpots = allSpotIndices.subtracting(takenSpots).sorted()
                let newSpots = Array(freeSpots.prefix(needed))
                for s in newSpots {
                    currentSpots.insert(s)
                    takenSpots.insert(s)
                }
            } else if currentSpots.count > carsNeeded {
                // Need fewer spots — remove the highest-indexed ones
                let toRemove = currentSpots.count - carsNeeded
                let sorted = currentSpots.sorted().reversed()
                for s in sorted.prefix(toRemove) {
                    currentSpots.remove(s)
                    takenSpots.remove(s)
                }
            }

            spotAssignments[app.id] = currentSpots
        }

        // Build PlacedCar array from assignments
        var placed: [PlacedCar] = []
        for app in state.apps {
            let color = colorAssignments[app.id] ?? AppColors.systemColor
            let spots = spotAssignments[app.id] ?? []

            for spotIndex in spots.sorted() {
                let info = layout.spotInfo(at: spotIndex)
                placed.append(PlacedCar(
                    id: "\(app.id)-\(spotIndex)",
                    appID: app.id,
                    appName: app.name,
                    color: color,
                    spotIndex: spotIndex,
                    frame: CGRect(x: info.x, y: info.y, width: info.w, height: info.h),
                    facing: info.facing,
                    isSystem: app.isSystem
                ))
            }
        }

        return placed
    }
}

// MARK: - Bytes formatting

extension UInt64 {
    var memoryString: String {
        let gb = Double(self) / 1_073_741_824
        if gb >= 1.0 { return String(format: "%.1f GB", gb) }
        let mb = Double(self) / 1_048_576
        return String(format: "%.0f MB", mb)
    }

    func percentOf(_ total: UInt64) -> String {
        guard total > 0 else { return "0%" }
        let pct = Double(self) / Double(total) * 100
        return String(format: "%.1f%%", pct)
    }
}
