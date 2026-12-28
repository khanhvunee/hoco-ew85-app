import AVFoundation
import CoreBluetooth
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    private var bridge: JieliIosBleBridge?

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        bridge = JieliIosBleBridge(messenger: engineBridge.applicationRegistrar.messenger())
    }
}

final class JieliIosBleBridge: NSObject, FlutterStreamHandler, CBCentralManagerDelegate, CBPeripheralDelegate {
    private let methodChannel: FlutterMethodChannel
    private let eventChannel: FlutterEventChannel
    private var eventSink: FlutterEventSink?

    private lazy var central: CBCentralManager = CBCentralManager(delegate: self, queue: .main)
    private var peripherals: [String: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var pendingServiceDiscoveries = 0

    private var pendingScanAfterPowerOn = false
    private var pendingConnectId: String?

    private let bridgeServiceUUIDs: [CBUUID] = [
        CBUUID(string: "AE00"),
        CBUUID(string: "AE30"),
        CBUUID(string: "FE00"),
        CBUUID(string: "FF00"),
        CBUUID(string: "FFE0"),
        CBUUID(string: "180F"),
        CBUUID(string: "180A"),
        CBUUID(string: "1800"),
        CBUUID(string: "1801"),
    ]

    init(messenger: FlutterBinaryMessenger) {
        methodChannel = FlutterMethodChannel(name: "com.aether.audio/ble", binaryMessenger: messenger)
        eventChannel = FlutterEventChannel(name: "com.aether.audio/ble_events", binaryMessenger: messenger)
        super.init()
        eventChannel.setStreamHandler(self)
        methodChannel.setMethodCallHandler(handleCall)
        configureAudioObserver()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureAudioObserver() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioRouteChange),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
    }

    @objc private func handleAudioRouteChange(_ note: Notification) {
        let route = currentBluetoothAudioOutput()
        emit([
            "type": "audioRoute",
            "name": route?.name ?? "",
            "id": route?.uid ?? "",
        ])
    }

    private func currentBluetoothAudioOutput() -> (name: String, uid: String)? {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let btOut = outputs.first(where: {
            $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE
        }) else {
            return nil
        }
        return (btOut.portName, btOut.uid)
    }

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        self.eventSink = events
        _ = central.state
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        self.eventSink = nil
        return nil
    }

    private func emit(_ payload: [String: Any]) {
        DispatchQueue.main.async { [weak self] in
            self?.eventSink?(payload)
        }
    }

    private func handleCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "getAdapterState":
            result(stateString(central.state))
        case "getAudioRouteName":
            result(currentBluetoothAudioOutput()?.name)
        case "getActiveAudioDevice":
            if let route = currentBluetoothAudioOutput() {
                result(["name": route.name, "id": route.uid])
            } else {
                result(nil)
            }
        case "startScan":
            startScan()
            result(true)
        case "stopScan":
            central.stopScan()
            result(true)
        case "connect":
            guard let args = call.arguments as? [String: Any],
                  let id = args["id"] as? String else {
                result(FlutterError(code: "INVALID_ARGS", message: "Missing id", details: nil))
                return
            }
            connect(id: id)
            result(true)
        case "pair":
            guard let args = call.arguments as? [String: Any],
                  let id = args["id"] as? String else {
                result(FlutterError(code: "INVALID_ARGS", message: "Missing id", details: nil))
                return
            }
            connect(id: id)
            result(true)
        case "disconnect":
            disconnect()
            result(true)
        case "write":
            guard let args = call.arguments as? [String: Any],
                  let raw = args["bytes"] as? [Int] else {
                result(FlutterError(code: "INVALID_ARGS", message: "Missing bytes", details: nil))
                return
            }
            write(bytes: raw.map { UInt8($0 & 0xFF) }, result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func stateString(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "on"
        case .poweredOff: return "off"
        case .unauthorized: return "unauthorized"
        case .unsupported: return "unsupported"
        default: return "unknown"
        }
    }

    private func startScan() {
        if central.state != .poweredOn {
            pendingScanAfterPowerOn = true
            _ = central.state
            return
        }
        pendingScanAfterPowerOn = false

        let activeName = currentBluetoothAudioOutput()?.name.lowercased()

        // 1. Register for GATT over BR/EDR connection events
        central.registerForConnectionEvents(options: [
            CBConnectionEventMatchingOption.serviceUUIDs: bridgeServiceUUIDs,
        ])

        // 2. Retrieve already-connected GATT peripherals
        let connected = central.retrieveConnectedPeripherals(withServices: bridgeServiceUUIDs)
        for p in connected {
            let isAudio = activeName != nil && !(p.name ?? "").isEmpty &&
                (p.name ?? "").lowercased() == activeName
            cacheAndEmitPeripheral(p, rssi: -36, paired: true, isActiveAudio: isAudio, advData: [:])
        }

        // 3. Scan for advertising BLE devices
        central.scanForPeripherals(withServices: nil, options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: true,
        ])
    }

    private func connect(id: String) {
        if central.state != .poweredOn {
            pendingConnectId = id
            _ = central.state
            return
        }
        pendingConnectId = nil
        central.stopScan()

        var target = peripherals[id]
        if target == nil, let uuid = UUID(uuidString: id) {
            target = central.retrievePeripherals(withIdentifiers: [uuid]).first
        }
        guard let peripheral = target else {
            emit(["type": "error", "message": "Không tìm thấy thiết bị BLE tương ứng (\(id))"])
            return
        }

        if let prev = activePeripheral, prev.identifier != peripheral.identifier {
            central.cancelPeripheralConnection(prev)
        }

        activePeripheral = peripheral
        writeChar = nil
        notifyChar = nil
        peripheral.delegate = self
        central.connect(peripheral, options: [
            CBConnectPeripheralOptionEnableTransportBridgingKey: true,
        ])
    }

    private func disconnect() {
        if let p = activePeripheral {
            central.cancelPeripheralConnection(p)
        }
        activePeripheral = nil
        writeChar = nil
        notifyChar = nil
    }

    private func write(bytes: [UInt8], result: @escaping FlutterResult) {
        guard let p = activePeripheral, let wc = writeChar else {
            result(FlutterError(code: "NOT_CONNECTED", message: "Chưa kết nối GATT", details: nil))
            return
        }
        let data = Data(bytes)
        let writeType: CBCharacteristicWriteType = wc.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse
        p.writeValue(data, for: wc, type: writeType)
        result(true)
    }

    private func cacheAndEmitPeripheral(
        _ peripheral: CBPeripheral,
        rssi: Int,
        paired: Bool,
        isActiveAudio: Bool,
        advData: [String: Any]
    ) {
        let id = peripheral.identifier.uuidString
        peripherals[id] = peripheral
        let advName = (advData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let localName = !advName.isEmpty ? advName : (peripheral.name ?? "")

        var mfgCompanyId = 0
        var mfgBytes: [Int] = []
        if let mfg = advData[CBAdvertisementDataManufacturerDataKey] as? Data, mfg.count >= 2 {
            let arr = [UInt8](mfg)
            mfgCompanyId = Int(arr[0]) | (Int(arr[1]) << 8)
            mfgBytes = arr.dropFirst(2).map { Int($0) }
        }

        var svcUuids: [String] = []
        if let uuids = advData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            svcUuids = uuids.map { $0.uuidString }
        }

        let activeName = currentBluetoothAudioOutput()?.name.lowercased()
        let lowerLocal = localName.lowercased()
        let nameMatches = activeName != nil && !lowerLocal.isEmpty &&
            (lowerLocal == activeName! ||
             (lowerLocal.count >= 4 && activeName!.contains(lowerLocal)) ||
             (activeName!.count >= 4 && lowerLocal.contains(activeName!)))
        let matchesAudio = isActiveAudio || nameMatches

        emit([
            "type": "deviceFound",
            "id": id,
            "name": localName,
            "rssi": rssi,
            "paired": paired,
            "isActiveAudio": matchesAudio,
            "mfgCompanyId": mfgCompanyId,
            "mfgBytes": mfgBytes,
            "serviceUuids": svcUuids,
        ])
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        emit(["type": "adapterState", "state": stateString(central.state)])
        if central.state == .poweredOn {
            if let pid = pendingConnectId {
                connect(id: pid)
            }
            if pendingScanAfterPowerOn {
                startScan()
            }
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        connectionEventDidOccur event: CBConnectionEvent,
        for peripheral: CBPeripheral
    ) {
        if event == .peerConnected {
            cacheAndEmitPeripheral(peripheral, rssi: -36, paired: true, isActiveAudio: true, advData: [:])
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let r = RSSI.intValue
        if r == 127 { return }
        cacheAndEmitPeripheral(peripheral, rssi: r, paired: false, isActiveAudio: false, advData: advertisementData)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        pendingServiceDiscoveries = 0
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        emit([
            "type": "error",
            "message": error?.localizedDescription ?? "Không thể kết nối BLE",
        ])
        emit(["type": "disconnected"])
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if activePeripheral?.identifier == peripheral.identifier {
            activePeripheral = nil
            writeChar = nil
            notifyChar = nil
            emit(["type": "disconnected", "message": error?.localizedDescription ?? ""])
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let err = error {
            emit(["type": "error", "message": err.localizedDescription])
            return
        }
        guard let services = peripheral.services, !services.isEmpty else {
            emit(["type": "error", "message": "Thiết bị không có dịch vụ GATT nào"])
            return
        }
        pendingServiceDiscoveries = services.count
        for svc in services {
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        pendingServiceDiscoveries -= 1
        if pendingServiceDiscoveries <= 0 {
            finalizeCharacteristics(for: peripheral)
        }
    }

    private func finalizeCharacteristics(for peripheral: CBPeripheral) {
        let services = peripheral.services ?? []
        var svcDescriptions: [String] = []

        for s in services {
            let cs = (s.characteristics ?? []).map { $0.uuid.uuidString }.joined(separator: ",")
            svcDescriptions.append("\(s.uuid.uuidString)[\(cs)]")
        }

        for s in services where s.uuid.uuidString.lowercased().contains("ae00") {
            for c in s.characteristics ?? [] {
                let cu = c.uuid.uuidString.lowercased()
                if cu.contains("ae01") { writeChar = c }
                if cu.contains("ae02") { notifyChar = c }
            }
        }

        if writeChar == nil || notifyChar == nil {
            let preferred = ["ae30", "fe00", "ff00", "ffe0", "fd00"]
            for s in services {
                let su = s.uuid.uuidString.lowercased()
                if preferred.contains(where: { su.contains($0) }) {
                    for c in s.characteristics ?? [] {
                        if writeChar == nil &&
                            (c.properties.contains(.writeWithoutResponse) || c.properties.contains(.write)) {
                            writeChar = c
                        }
                        if notifyChar == nil &&
                            (c.properties.contains(.notify) || c.properties.contains(.indicate)) {
                            notifyChar = c
                        }
                    }
                    if writeChar != nil && notifyChar != nil { break }
                }
            }
        }

        if writeChar == nil || notifyChar == nil {
            for s in services {
                let su = s.uuid.uuidString.lowercased()
                if su == "1800" || su == "1801" || su.hasPrefix("00001800") || su.hasPrefix("00001801") {
                    continue
                }
                for c in s.characteristics ?? [] {
                    if writeChar == nil &&
                        (c.properties.contains(.writeWithoutResponse) || c.properties.contains(.write)) {
                        writeChar = c
                    }
                    if notifyChar == nil &&
                        (c.properties.contains(.notify) || c.properties.contains(.indicate)) {
                        notifyChar = c
                    }
                }
            }
        }

        guard let nc = notifyChar, writeChar != nil else {
            emit([
                "type": "error",
                "message": "Không tìm thấy kênh điều khiển BLE (AE00). Services: \(svcDescriptions.joined(separator: "; "))",
            ])
            central.cancelPeripheralConnection(peripheral)
            return
        }

        peripheral.setNotifyValue(true, for: nc)
        emit([
            "type": "connected",
            "id": peripheral.identifier.uuidString,
            "name": peripheral.name ?? "",
            "transport": "BLE/GATT",
            "services": svcDescriptions,
        ])
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, !data.isEmpty else { return }
        emit([
            "type": "data",
            "bytes": data.map { Int($0) },
        ])
    }
}
