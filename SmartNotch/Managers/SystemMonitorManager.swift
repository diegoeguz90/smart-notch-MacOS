import AppKit
import Darwin
import Foundation

/// Tipo de exceso detectado por el monitor del sistema.
enum SystemAlertKind: String, CaseIterable, Identifiable, Sendable {
    case cpu
    case ram
    case ssd
    case temperature

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: return "CPU elevada"
        case .ram: return "RAM elevada"
        case .ssd: return "SSD casi lleno"
        case .temperature: return "Temperatura alta"
        }
    }

    var systemImage: String {
        switch self {
        case .cpu: return "cpu"
        case .ram: return "memorychip"
        case .ssd: return "internaldrive"
        case .temperature: return "thermometer.high"
        }
    }
}

/// Monitor ligero de recursos del sistema (CPU, RAM/Swap, SSD, temperatura) con alertas por umbral.
@MainActor
final class SystemMonitorManager: ObservableObject {
    // MARK: - Métricas publicadas
    @Published private(set) var cpuUsage: Double = 0
    @Published private(set) var cpuHistory: [Double] = Array(repeating: 0, count: 20)

    @Published private(set) var ramUsedGB: Double = 0
    @Published private(set) var ramTotalGB: Double = 0
    @Published private(set) var ramUsagePercent: Double = 0

    @Published private(set) var swapUsedGB: Double = 0
    @Published private(set) var swapTotalGB: Double = 0

    @Published private(set) var ssdUsedGB: Double = 0
    @Published private(set) var ssdTotalGB: Double = 0
    @Published private(set) var ssdUsagePercent: Double = 0

    @Published private(set) var temperatureCelsius: Double? = nil
    @Published private(set) var thermalState: ProcessInfo.ThermalState = .nominal

    @Published private(set) var activeAlerts: Set<SystemAlertKind> = []
    @Published private(set) var lastAlertMessage: String? = nil

    var hasActiveAlert: Bool { !activeAlerts.isEmpty }

    // MARK: - Configuración de alertas (persistente)
    @Published var alertsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(alertsEnabled, forKey: Keys.alertsEnabled)
            if !alertsEnabled {
                activeAlerts.removeAll()
                lastAlertMessage = nil
            }
        }
    }

    @Published var soundAlertsEnabled: Bool {
        didSet { UserDefaults.standard.set(soundAlertsEnabled, forKey: Keys.soundAlertsEnabled) }
    }

    @Published var notificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(notificationsEnabled, forKey: Keys.notificationsEnabled)
        }
    }

    @Published var cpuThreshold: Double {
        didSet { UserDefaults.standard.set(cpuThreshold, forKey: Keys.cpuThreshold) }
    }

    @Published var ramThreshold: Double {
        didSet { UserDefaults.standard.set(ramThreshold, forKey: Keys.ramThreshold) }
    }

    @Published var ssdThreshold: Double {
        didSet { UserDefaults.standard.set(ssdThreshold, forKey: Keys.ssdThreshold) }
    }

    @Published var tempThreshold: Double {
        didSet { UserDefaults.standard.set(tempThreshold, forKey: Keys.tempThreshold) }
    }

    // MARK: - Privado
    private let samplingQueue = DispatchQueue(label: "com.smartnotch.systemmonitor", qos: .utility)
    private let sampler = SystemSampler()
    private var timer: Timer?
    private var isSampling = false

    private var lastAlertDates: [SystemAlertKind: Date] = [:]
    private var consecutiveBreaches: [SystemAlertKind: Int] = [:]

    private let alertCooldown: TimeInterval = 120

    private enum Keys {
        static let alertsEnabled = "smartnotch.sysmon.alertsEnabled"
        static let soundAlertsEnabled = "smartnotch.sysmon.soundAlertsEnabled"
        static let notificationsEnabled = "smartnotch.sysmon.notificationsEnabled"
        static let cpuThreshold = "smartnotch.sysmon.cpuThreshold"
        static let ramThreshold = "smartnotch.sysmon.ramThreshold"
        static let ssdThreshold = "smartnotch.sysmon.ssdThreshold"
        static let tempThreshold = "smartnotch.sysmon.tempThreshold"
    }

    init() {
        let defaults = UserDefaults.standard
        self.alertsEnabled = defaults.object(forKey: Keys.alertsEnabled) as? Bool ?? true
        self.soundAlertsEnabled = defaults.object(forKey: Keys.soundAlertsEnabled) as? Bool ?? true
        self.notificationsEnabled = defaults.object(forKey: Keys.notificationsEnabled) as? Bool ?? true

        let storedCPU = defaults.double(forKey: Keys.cpuThreshold)
        self.cpuThreshold = storedCPU > 0 ? storedCPU : 85

        let storedRAM = defaults.double(forKey: Keys.ramThreshold)
        self.ramThreshold = storedRAM > 0 ? storedRAM : 85

        let storedSSD = defaults.double(forKey: Keys.ssdThreshold)
        self.ssdThreshold = storedSSD > 0 ? storedSSD : 90

        let storedTemp = defaults.double(forKey: Keys.tempThreshold)
        self.tempThreshold = storedTemp > 0 ? storedTemp : 85

        startMonitoring()
    }

    deinit {
        timer?.invalidate()
    }

    func startMonitoring() {
        refreshNow()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }
    }

    func refreshNow() {
        guard !isSampling else { return }
        isSampling = true

        let sampler = self.sampler
        samplingQueue.async { [weak self] in
            let sample = sampler.collectSample()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.apply(sample)
                self.isSampling = false
            }
        }
    }

    func triggerTestAlert() {
        let message = "Prueba de alerta: monitoreo del sistema activo."
        lastAlertMessage = message
        if soundAlertsEnabled {
            playAlertSound()
        }
        NotificationManager.shared.notify(
            title: "SmartNotch · Monitor",
            message: message,
            kind: .info,
            sendSystemNotification: notificationsEnabled
        )
    }

    // MARK: - Aplicación de métricas y evaluación de alertas
    private func apply(_ sample: SystemSample) {
        cpuUsage = sample.cpuPercent
        var history = cpuHistory
        history.append(sample.cpuPercent)
        if history.count > 20 {
            history.removeFirst(history.count - 20)
        }
        cpuHistory = history

        ramUsedGB = sample.ramUsedGB
        ramTotalGB = sample.ramTotalGB
        ramUsagePercent = sample.ramPercent
        swapUsedGB = sample.swapUsedGB
        swapTotalGB = sample.swapTotalGB

        ssdUsedGB = sample.ssdUsedGB
        ssdTotalGB = sample.ssdTotalGB
        ssdUsagePercent = sample.ssdPercent

        temperatureCelsius = sample.temperatureCelsius
        thermalState = sample.thermalState

        evaluateAlerts(sample)
    }

    private func evaluateAlerts(_ sample: SystemSample) {
        guard alertsEnabled else {
            activeAlerts.removeAll()
            return
        }

        let cpuBreached = sample.cpuPercent >= cpuThreshold
        let ramBreached = sample.ramPercent >= ramThreshold
        let ssdBreached = sample.ssdPercent >= ssdThreshold
        let tempBreached: Bool = {
            if let temp = sample.temperatureCelsius {
                return temp >= tempThreshold
            }
            return sample.thermalState == .serious || sample.thermalState == .critical
        }()

        checkBreach(
            kind: .cpu,
            breached: cpuBreached,
            requiredSamples: 3,
            detail: String(format: "Uso de CPU en %.0f%% (umbral %.0f%%).", sample.cpuPercent, cpuThreshold)
        )
        checkBreach(
            kind: .ram,
            breached: ramBreached,
            requiredSamples: 2,
            detail: String(format: "Memoria RAM al %.0f%% (%.1f / %.1f GB).", sample.ramPercent, sample.ramUsedGB, sample.ramTotalGB)
        )
        checkBreach(
            kind: .ssd,
            breached: ssdBreached,
            requiredSamples: 2,
            detail: String(format: "Disco SSD al %.0f%% (%.0f / %.0f GB).", sample.ssdPercent, sample.ssdUsedGB, sample.ssdTotalGB)
        )
        let tempDetail: String = {
            if let temp = sample.temperatureCelsius {
                return String(format: "Temperatura en %.0f°C (umbral %.0f°C).", temp, tempThreshold)
            }
            return "Estado térmico elevado en el sistema."
        }()
        checkBreach(
            kind: .temperature,
            breached: tempBreached,
            requiredSamples: 3,
            detail: tempDetail
        )
    }

    private func checkBreach(kind: SystemAlertKind, breached: Bool, requiredSamples: Int, detail: String) {
        if breached {
            let count = (consecutiveBreaches[kind] ?? 0) + 1
            consecutiveBreaches[kind] = count
            guard count >= requiredSamples else { return }

            activeAlerts.insert(kind)

            let now = Date()
            if let last = lastAlertDates[kind], now.timeIntervalSince(last) < alertCooldown {
                return
            }

            lastAlertDates[kind] = now
            lastAlertMessage = "\(kind.title): \(detail)"

            if soundAlertsEnabled {
                playAlertSound()
            }
            NotificationManager.shared.notify(
                title: "SmartNotch · \(kind.title)",
                message: detail,
                kind: .warning,
                sendSystemNotification: notificationsEnabled
            )
        } else {
            consecutiveBreaches[kind] = 0
            activeAlerts.remove(kind)
            if activeAlerts.isEmpty {
                lastAlertMessage = nil
            }
        }
    }

    private func playAlertSound() {
        if let sound = NSSound(named: NSSound.Name("Sosumi")) ?? NSSound(named: NSSound.Name("Basso")) {
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    // Recolección de métricas delegada a SystemSampler en samplingQueue.
}

private final class SystemSampler: @unchecked Sendable {
    private var previousCPUInfo: processor_info_array_t?
    private var previousCPUInfoCount: mach_msg_type_number_t = 0

    deinit {
        if let prev = previousCPUInfo {
            let size = vm_size_t(MemoryLayout<integer_t>.stride * Int(previousCPUInfoCount))
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prev), size)
        }
    }

    func collectSample() -> SystemSample {
        let cpu = readCPUUsage()
        let (ramUsed, ramTotal, ramPct) = readRAMUsage()
        let (swapUsed, swapTotal) = readSwapUsage()
        let (ssdUsed, ssdTotal, ssdPct) = readSSDUsage()
        let temp = readTemperatureCelsius()
        let thermal = ProcessInfo.processInfo.thermalState

        return SystemSample(
            cpuPercent: cpu,
            ramUsedGB: ramUsed,
            ramTotalGB: ramTotal,
            ramPercent: ramPct,
            swapUsedGB: swapUsed,
            swapTotalGB: swapTotal,
            ssdUsedGB: ssdUsed,
            ssdTotalGB: ssdTotal,
            ssdPercent: ssdPct,
            temperatureCelsius: temp,
            thermalState: thermal
        )
    }

    private func readCPUUsage() -> Double {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let currentInfo = cpuInfo else {
            return 0
        }

        // Acceso protegido en samplingQueue
        var totalUsage: Double = 0
        if let prevInfo = previousCPUInfo, previousCPUInfoCount == numCPUInfo {
            var inUseSum: Double = 0
            var totalSum: Double = 0

            for i in 0..<Int(numCPUs) {
                let offset = Int(CPU_STATE_MAX) * i
                let user = Double(currentInfo[offset + Int(CPU_STATE_USER)] - prevInfo[offset + Int(CPU_STATE_USER)])
                let sys = Double(currentInfo[offset + Int(CPU_STATE_SYSTEM)] - prevInfo[offset + Int(CPU_STATE_SYSTEM)])
                let nice = Double(currentInfo[offset + Int(CPU_STATE_NICE)] - prevInfo[offset + Int(CPU_STATE_NICE)])
                let idle = Double(currentInfo[offset + Int(CPU_STATE_IDLE)] - prevInfo[offset + Int(CPU_STATE_IDLE)])

                let inUse = max(0, user + sys + nice)
                let total = max(0, inUse + idle)
                inUseSum += inUse
                totalSum += total
            }

            if totalSum > 0 {
                totalUsage = (inUseSum / totalSum) * 100.0
            }

            let prevSize = vm_size_t(MemoryLayout<integer_t>.stride * Int(previousCPUInfoCount))
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prevInfo), prevSize)
        }

        previousCPUInfo = currentInfo
        previousCPUInfoCount = numCPUInfo
        return min(max(totalUsage, 0), 100)
    }

    private func readRAMUsage() -> (usedGB: Double, totalGB: Double, percent: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let hostPort = mach_host_self()

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(hostPort, HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return (0, totalGB, 0)
        }

        var pageSize: vm_size_t = 0
        host_page_size(hostPort, &pageSize)
        let pageBytes = Double(pageSize)

        let active = Double(stats.active_count) * pageBytes
        let wired = Double(stats.wire_count) * pageBytes
        let compressed = Double(stats.compressor_page_count) * pageBytes
        let usedBytes = min(totalBytes, active + wired + compressed)

        let usedGB = usedBytes / 1_073_741_824.0
        let percent = totalBytes > 0 ? (usedBytes / totalBytes) * 100.0 : 0
        return (usedGB, totalGB, min(max(percent, 0), 100))
    }

    private func readSwapUsage() -> (usedGB: Double, totalGB: Double) {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        let res = sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        guard res == 0 else { return (0, 0) }
        let usedGB = Double(swap.xsu_used) / 1_073_741_824.0
        let totalGB = Double(swap.xsu_total) / 1_073_741_824.0
        return (usedGB, totalGB)
    }

    private func readSSDUsage() -> (usedGB: Double, totalGB: Double, percent: Double) {
        let rootURL = URL(fileURLWithPath: "/")
        if let values = try? rootURL.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = values.volumeTotalCapacity,
           let available = values.volumeAvailableCapacityForImportantUsage,
           total > 0 {
            let totalBytes = Double(total)
            let availBytes = Double(max(0, available))
            let usedBytes = max(0, totalBytes - availBytes)
            let totalGB = totalBytes / 1_000_000_000.0
            let usedGB = usedBytes / 1_000_000_000.0
            let percent = (usedBytes / totalBytes) * 100.0
            return (usedGB, totalGB, min(max(percent, 0), 100))
        }

        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: "/"),
           let total = (attrs[.systemSize] as? NSNumber)?.doubleValue,
           let free = (attrs[.systemFreeSize] as? NSNumber)?.doubleValue,
           total > 0 {
            let used = max(0, total - free)
            return (used / 1_000_000_000.0, total / 1_000_000_000.0, (used / total) * 100.0)
        }

        return (0, 0, 0)
    }

    private func readTemperatureCelsius() -> Double? {
        HIDTemperatureReader.shared.readAverageCPUTemperature()
    }
}

private struct SystemSample: Sendable {
    let cpuPercent: Double
    let ramUsedGB: Double
    let ramTotalGB: Double
    let ramPercent: Double
    let swapUsedGB: Double
    let swapTotalGB: Double
    let ssdUsedGB: Double
    let ssdTotalGB: Double
    let ssdPercent: Double
    let temperatureCelsius: Double?
    let thermalState: ProcessInfo.ThermalState
}

/// Lector de sensores térmicos vía IOHIDEventSystemClient (sin dependencias externas).
private final class HIDTemperatureReader: @unchecked Sendable {
    static let shared = HIDTemperatureReader()

    private typealias CreateFunc = @convention(c) (CFAllocator?) -> CFTypeRef?
    private typealias SetMatchingFunc = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias CopyServicesFunc = @convention(c) (CFTypeRef) -> CFArray?
    private typealias CopyEventFunc = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> CFTypeRef?
    private typealias GetFloatValueFunc = @convention(c) (CFTypeRef, Int32) -> Double
    private typealias CopyPropertyFunc = @convention(c) (CFTypeRef, CFString) -> CFTypeRef?

    private let create: CreateFunc?
    private let setMatching: SetMatchingFunc?
    private let copyServices: CopyServicesFunc?
    private let copyEvent: CopyEventFunc?
    private let getFloatValue: GetFloatValueFunc?
    private let copyProperty: CopyPropertyFunc?

    private init() {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
              let createPtr = dlsym(handle, "IOHIDEventSystemClientCreate"),
              let setMatchPtr = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
              let copySvcPtr = dlsym(handle, "IOHIDEventSystemClientCopyServices"),
              let copyEvtPtr = dlsym(handle, "IOHIDServiceClientCopyEvent"),
              let getFloatPtr = dlsym(handle, "IOHIDEventGetFloatValue"),
              let copyPropPtr = dlsym(handle, "IOHIDServiceClientCopyProperty") else {
            self.create = nil
            self.setMatching = nil
            self.copyServices = nil
            self.copyEvent = nil
            self.getFloatValue = nil
            self.copyProperty = nil
            return
        }

        self.create = unsafeBitCast(createPtr, to: CreateFunc.self)
        self.setMatching = unsafeBitCast(setMatchPtr, to: SetMatchingFunc.self)
        self.copyServices = unsafeBitCast(copySvcPtr, to: CopyServicesFunc.self)
        self.copyEvent = unsafeBitCast(copyEvtPtr, to: CopyEventFunc.self)
        self.getFloatValue = unsafeBitCast(getFloatPtr, to: GetFloatValueFunc.self)
        self.copyProperty = unsafeBitCast(copyPropPtr, to: CopyPropertyFunc.self)
    }

    func readAverageCPUTemperature() -> Double? {
        guard let create, let setMatching, let copyServices, let copyEvent, let getFloatValue, let copyProperty else {
            return nil
        }

        guard let client = create(kCFAllocatorDefault) else { return nil }
        let matching: [String: Any] = ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5]
        setMatching(client, matching as CFDictionary)

        guard let services = copyServices(client) as? [AnyObject] else { return nil }

        var cpuTemps: [Double] = []
        var allTemps: [Double] = []

        for service in services {
            guard let event = copyEvent(service, 15, 0, 0) else { continue }
            let value = getFloatValue(event, 15 << 16)
            guard value > 10 && value < 125 else { continue }

            allTemps.append(value)
            if let name = copyProperty(service, "Product" as CFString) as? String {
                let upper = name.uppercased()
                if upper.contains("PMU") || upper.contains("SOC") || upper.contains("CPU") || upper.contains("TDIE") || upper.contains("ACC") {
                    cpuTemps.append(value)
                }
            }
        }

        let target = cpuTemps.isEmpty ? allTemps : cpuTemps
        guard !target.isEmpty else { return nil }
        return target.reduce(0, +) / Double(target.count)
    }
}
