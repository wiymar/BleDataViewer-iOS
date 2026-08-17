import Combine
import CoreBluetooth
import Foundation

/// 扫描到的 BLE 设备
struct ScanDevice: Identifiable {
    let id: UUID
    let name: String?
    let rssi: Int
}

/// BLE 连接状态
enum ConnectionState {
    case disconnected
    case connecting
    case connected
}

/// CoreBluetooth 管理：扫描 → 连接 → 发现服务 → 订阅通知 → 解析数据 → 断线自动重连
final class BleManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {

    // 与安卓版一致的 UUID
    static let serviceUUID = CBUUID(string: "0000ffe0-0000-1000-8000-00805f9b34fb")
    static let notifyCharUUID = CBUUID(string: "0000ffe4-0000-1000-8000-00805f9b34fb")
    // CCCD: 00002902-0000-1000-8000-00805f9b34fb（iOS 的 setNotifyValue 会自动写，无需手动）

    // 目标设备广播名前缀（忽略大小写，前缀匹配）：
    // 1) 血氧仪: "Yuwell BO-YX50Xx-0000"  -> 前缀 "yuwell bo-yx50"
    // 2) 制氧机: "HYX506x-0000"           -> 前缀 "hyx506"
    static let adNamePrefixes = ["yuwell bo-yx50", "hyx506"]

    // 自动重连配置
    static let reconnectDelay: TimeInterval = 2.0
    static let maxServiceDiscoveryRetries = 3

    @Published var scanResults: [ScanDevice] = []
    @Published var connectionState: ConnectionState = .disconnected
    @Published var reconnecting = false
    @Published var receivedData: SwData?
    @Published var errorMessage: String?
    @Published var rawFrameCount = 0
    @Published var parseErrorCount = 0
    @Published var showAllDevices = false

    private var centralManager: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var peripheralMap: [UUID: CBPeripheral] = [:]
    private var notifyCharacteristic: CBCharacteristic?
    private var dataBuffer: [UInt8] = []

    // 自动重连状态
    private var autoReconnect = false
    private var reconnectNotified = false
    private var serviceDiscoveryAttempts = 0
    private var reconnectWorkItem: DispatchWorkItem?
    private var scanTimer: Timer?

    var isBluetoothEnabled: Bool {
        centralManager.state == .poweredOn
    }

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - 广播名匹配

    /// 判断广播名是否匹配目标设备前缀（忽略大小写）
    func matchesTargetName(_ name: String?) -> Bool {
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return false }
        let lower = name.lowercased()
        return Self.adNamePrefixes.contains { lower.hasPrefix($0) }
    }

    // MARK: - 扫描

    func startScan(timeout: TimeInterval = 15) {
        guard centralManager.state == .poweredOn else {
            errorMessage = "蓝牙未开启，请先打开蓝牙"
            return
        }
        scanResults = []
        scanTimer?.invalidate()
        centralManager.scanForPeripherals(withServices: nil,
                                          options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        scanTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            self?.stopScan()
        }
    }

    func stopScan() {
        scanTimer?.invalidate()
        scanTimer = nil
        if centralManager.isScanning {
            centralManager.stopScan()
        }
    }

    func restartScan() {
        stopScan()
        startScan()
    }

    func setShowAllDevices(_ show: Bool) {
        showAllDevices = show
    }

    // MARK: - 连接 / 断开

    func connect(_ device: ScanDevice) {
        stopScan()
        guard let target = peripheralMap[device.id]
            ?? centralManager.retrievePeripherals(withIdentifiers: [device.id]).first else {
            errorMessage = "无法获取设备，请重新扫描"
            return
        }
        self.peripheral = target
        target.delegate = self
        autoReconnect = true
        reconnectNotified = false
        serviceDiscoveryAttempts = 0
        cancelReconnect()
        reconnecting = false
        connectionState = .connecting
        centralManager.connect(target, options: nil)
    }

    /// 用户手动断开：关闭自动重连
    func disconnect() {
        autoReconnect = false
        cancelReconnect()
        reconnecting = false
        if let peripheral = peripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
    }

    // MARK: - 自动重连

    private func scheduleReconnect() {
        cancelReconnect()
        guard autoReconnect, centralManager.state == .poweredOn else {
            reconnecting = false
            return
        }
        if !reconnectNotified {
            reconnectNotified = true
            errorMessage = "连接断开，正在自动重连..."
        }
        reconnecting = true
        let workItem = DispatchWorkItem { [weak self] in
            self?.attemptReconnect()
        }
        reconnectWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.reconnectDelay, execute: workItem)
    }

    private func attemptReconnect() {
        guard autoReconnect, centralManager.state == .poweredOn, let peripheral = peripheral else {
            reconnecting = false
            return
        }
        reconnecting = true
        connectionState = .connecting
        peripheral.delegate = self
        centralManager.connect(peripheral, options: nil)
    }

    private func cancelReconnect() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
    }

    // MARK: - 服务发现与通知

    private func discoverServices(on peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.serviceUUID])
    }

    private func retryServiceDiscovery(_ peripheral: CBPeripheral) {
        guard serviceDiscoveryAttempts < Self.maxServiceDiscoveryRetries else {
            errorMessage = "未找到目标服务/特征 (FFE0/FFE4)"
            return
        }
        serviceDiscoveryAttempts += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self,
                  self.autoReconnect,
                  self.connectionState == .connected else { return }
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            break
        case .poweredOff:
            // 蓝牙被关闭：停止自动重连（避免空转）
            autoReconnect = false
            cancelReconnect()
            reconnecting = false
            connectionState = .disconnected
            errorMessage = "蓝牙已关闭"
        case .unauthorized:
            errorMessage = "未授权蓝牙权限，请在 设置 > 隐私与安全性 > 蓝牙 中允许"
        case .unsupported:
            errorMessage = "此设备不支持蓝牙"
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
        // 默认只保留广播名匹配目标前缀的设备；打开"显示全部"则不过滤
        if !showAllDevices && !matchesTargetName(name) {
            return
        }
        let device = ScanDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
        peripheralMap[peripheral.identifier] = peripheral
        if !scanResults.contains(where: { $0.id == device.id }) {
            scanResults.append(device)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        cancelReconnect()
        reconnecting = false
        reconnectNotified = false
        serviceDiscoveryAttempts = 0
        connectionState = .connected
        peripheral.delegate = self
        // 设备重启后 CCCD 通知配置会丢失，必须重新 discoverServices + 重新订阅
        discoverServices(on: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connectionState = .disconnected
        scheduleReconnect()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectionState = .disconnected
        if autoReconnect && central.state == .poweredOn {
            scheduleReconnect()
        } else {
            reconnecting = false
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if error != nil {
            retryServiceDiscovery(peripheral)
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
            retryServiceDiscovery(peripheral)
            return
        }
        peripheral.discoverCharacteristics([Self.notifyCharUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == Self.notifyCharUUID }) else {
            retryServiceDiscovery(peripheral)
            return
        }
        serviceDiscoveryAttempts = 0
        notifyCharacteristic = characteristic
        // 开启通知（iOS 自动写入 CCCD 0x2902）
        peripheral.setNotifyValue(true, for: characteristic)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error {
            errorMessage = "通知订阅失败: \(error.localizedDescription)"
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.uuid == Self.notifyCharUUID,
              let value = characteristic.value else { return }

        dataBuffer.append(contentsOf: [UInt8](value))
        let results = ProtocolParser.extractFrames(from: &dataBuffer)
        for result in results {
            if result.valid, let data = result.data {
                receivedData = data
                rawFrameCount += 1
            } else {
                parseErrorCount += 1
            }
        }
    }
}
