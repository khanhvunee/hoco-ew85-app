import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../protocol/jieli_adv_parser.dart';
import '../protocol/jieli_auth.dart';
import '../protocol/jieli_rcsp.dart';

enum ConnectionPhase {
  disconnected,
  scanning,
  connecting,
  authenticating,
  connected,
}

class DiscoveredEw85 {
  final BluetoothDevice device;
  final String name;
  final int rssi;
  final JieliAdvPacket? adv;
  final DateTime lastSeen;
  final bool isSystemPaired;

  const DiscoveredEw85({
    required this.device,
    required this.name,
    required this.rssi,
    this.adv,
    required this.lastSeen,
    this.isSystemPaired = false,
  });
}

class BleLogEntry {
  final DateTime time;
  final String direction; // TX, RX, INFO, ERR
  final String message;

  const BleLogEntry({
    required this.time,
    required this.direction,
    required this.message,
  });
}

class EqPreset {
  final int id;
  final String name;
  final List<int> gains;

  const EqPreset(this.id, this.name, this.gains);
}

class Ew85Controller extends ChangeNotifier {
  static const List<String> eqBandLabels = [
    '31',
    '62',
    '125',
    '250',
    '500',
    '1k',
    '2k',
    '4k',
    '8k',
    '16k',
  ];

  static const List<EqPreset> eqPresets = [
    EqPreset(0, 'Bình thường', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
    EqPreset(1, 'Pop', [3, 2, 0, -1, -2, 0, 2, 3, 2, 1]),
    EqPreset(2, 'Rock', [5, 4, 2, -1, -2, 0, 2, 4, 5, 4]),
    EqPreset(3, 'Jazz', [3, 2, 1, 2, -1, -1, 0, 2, 3, 4]),
    EqPreset(4, 'Cổ điển', [4, 3, 2, 1, 0, 0, -1, 1, 3, 4]),
    EqPreset(5, 'Bass Boost', [7, 6, 4, 2, 0, 0, 0, 1, 2, 2]),
    EqPreset(6, 'Tùy chỉnh', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  ];

  final JieliRcspCodec _codec = JieliRcspCodec();
  final RcspStreamParser _parser = RcspStreamParser();
  final List<BleLogEntry> logs = [];

  ConnectionPhase phase = ConnectionPhase.disconnected;
  bool demoMode = false;
  bool autoPopupEnabled = true;
  bool useVendorAncFallback = false;
  bool showAllBleDevices = false;
  String? statusError;

  final Ew85DeviceState state = Ew85DeviceState();
  final Map<String, DiscoveredEw85> discoveredDevices = {};
  DiscoveredEw85? popupCandidate;
  bool isPopupVisible = false;
  int _lastPopupSeq = -1;
  String? _lastPopupDeviceId;
  DateTime? _lastPopupShownAt;

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeChar;
  BluetoothCharacteristic? _notifyChar;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _notifySub;
  Timer? _pollTimer;
  Timer? _findTimer;

  // Auth state
  Uint8List? _authChallenge;
  String _authPhase = 'idle';
  Timer? _authTimer;
  Completer<void>? _authCompleter;

  // Finding state
  bool isFindingLeft = false;
  bool isFindingRight = false;

  // Custom EQ saved locally
  List<int> savedCustomEq = List<int>.filled(10, 0);

  Ew85Controller() {
    _loadPrefs();
  }

  bool get isReady => demoMode || phase == ConnectionPhase.connected;

  String? get connectedDeviceId => _connectedDevice?.remoteId.str;

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    autoPopupEnabled = prefs.getBool('auto_popup') ?? true;
    demoMode = prefs.getBool('demo_mode') ?? false;
    useVendorAncFallback = prefs.getBool('vendor_anc') ?? false;
    final eqStr = prefs.getString('custom_eq');
    if (eqStr != null) {
      final parsed = eqStr
          .split(',')
          .map((e) => int.tryParse(e) ?? 0)
          .take(10)
          .toList();
      if (parsed.length == 10) {
        savedCustomEq = parsed;
        if (demoMode) {
          state.eqGains = List<int>.from(savedCustomEq);
        }
      }
    }
    if (demoMode) {
      _populateDemoState();
    }
    notifyListeners();
  }

  void _populateDemoState() {
    state.name = 'Hoco EW85';
    state.leftBattery = const BatterySlot(level: 92, isCharging: false);
    state.rightBattery = const BatterySlot(level: 88, isCharging: false);
    state.caseBattery = const BatterySlot(level: 75, isCharging: true);
    state.ancMode = AncMode.anc;
    state.supportedAncModes = {0, 1, 2};
    state.gameMode = false;
    state.vid = 0x05D6;
    state.pid = 0x0085;
  }

  Future<void> setDemoMode(bool enabled) async {
    demoMode = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('demo_mode', enabled);
    if (enabled) {
      _populateDemoState();
      _log('INFO', 'Đã bật chế độ Demo Hoco EW85');
    } else {
      _log('INFO', 'Đã tắt chế độ Demo');
    }
    notifyListeners();
  }

  Future<void> setAutoPopup(bool enabled) async {
    autoPopupEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_popup', enabled);
    notifyListeners();
  }

  Future<void> setVendorAncFallback(bool enabled) async {
    useVendorAncFallback = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('vendor_anc', enabled);
    notifyListeners();
  }

  void setShowAllBleDevices(bool value) {
    showAllBleDevices = value;
    notifyListeners();
    if (phase != ConnectionPhase.scanning) {
      startScan();
    }
  }

  void triggerPopupPreview() {
    if (demoMode && state.leftBattery == null) {
      _populateDemoState();
    }
    isPopupVisible = true;
    notifyListeners();
  }

  void dismissPopup() {
    isPopupVisible = false;
    notifyListeners();
  }

  Future<bool> ensurePermissions() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final scanOk = statuses[Permission.bluetoothScan]?.isGranted == true;
      final connectOk =
          statuses[Permission.bluetoothConnect]?.isGranted == true;
      final locOk = statuses[Permission.locationWhenInUse]?.isGranted == true;

      // Android 12+ needs bluetoothScan + bluetoothConnect; Android <=11 relies on location
      final ok = (scanOk && connectOk) || locOk;
      if (!ok) {
        statusError =
            'Vui lòng cấp quyền Bluetooth (Thiết bị lân cận) và Vị trí trong Cài đặt ứng dụng.';
        _log('ERR', statusError!);
        notifyListeners();
      }
      return ok;
    }
    return true;
  }

  Future<BluetoothAdapterState> _waitAdapterReady() async {
    try {
      return await FlutterBluePlus.adapterState
          .where((s) =>
              s != BluetoothAdapterState.unknown &&
              s != BluetoothAdapterState.turningOn)
          .first
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      return await FlutterBluePlus.adapterState.first;
    }
  }

  Future<void> _loadPairedAndSystemDevices() async {
    try {
      // iOS & Android: retrieve peripherals already connected to system audio/GATT
      final sys = await FlutterBluePlus.systemDevices([
        Guid(JieliUuids.serviceAe00),
        Guid('00001800-0000-1000-8000-00805f9b34fb'),
        Guid('0000180a-0000-1000-8000-00805f9b34fb'),
      ]);
      for (final d in sys) {
        final id = d.remoteId.str;
        final name = d.platformName.isNotEmpty ? d.platformName : 'System BT ($id)';
        discoveredDevices[id] = DiscoveredEw85(
          device: d,
          name: name,
          rssi: -40,
          lastSeen: DateTime.now(),
          isSystemPaired: true,
        );
      }
    } catch (e) {
      _log('INFO', 'systemDevices: $e');
    }

    if (Platform.isAndroid) {
      try {
        final bonded = await FlutterBluePlus.bondedDevices;
        for (final d in bonded) {
          final id = d.remoteId.str;
          final name =
              d.platformName.isNotEmpty ? d.platformName : 'Paired BT ($id)';
          final existing = discoveredDevices[id];
          discoveredDevices[id] = DiscoveredEw85(
            device: d,
            name: name,
            rssi: existing?.rssi ?? -45,
            adv: existing?.adv,
            lastSeen: DateTime.now(),
            isSystemPaired: true,
          );
        }
      } catch (e) {
        _log('INFO', 'bondedDevices: $e');
      }
    }
  }

  Future<void> startScan({bool backgroundForPopup = false}) async {
    statusError = null;
    final granted = await ensurePermissions();
    if (!granted) return;

    try {
      final adapterState = await _waitAdapterReady();
      if (adapterState == BluetoothAdapterState.unauthorized) {
        statusError =
            'App chưa được cấp quyền Bluetooth. Vào Cài đặt → Quyền riêng tư → Bluetooth để bật cho Hoco EW85.';
        _log('ERR', statusError!);
        notifyListeners();
        return;
      }
      if (adapterState != BluetoothAdapterState.on) {
        statusError =
            'Bluetooth chưa sẵn sàng ($adapterState). Hãy bật Bluetooth trên điện thoại rồi thử lại.';
        _log('ERR', statusError!);
        notifyListeners();
        return;
      }

      if (!backgroundForPopup && phase == ConnectionPhase.disconnected) {
        phase = ConnectionPhase.scanning;
      }
      discoveredDevices.clear();
      await _loadPairedAndSystemDevices();
      notifyListeners();

      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        var changed = false;
        for (final r in results) {
          final advName = r.advertisementData.advName.isNotEmpty
              ? r.advertisementData.advName
              : r.device.platformName;
          final uuids = r.advertisementData.serviceUuids
              .map((u) => u.str)
              .toList();
          final mfg = r.advertisementData.manufacturerData;

          JieliAdvPacket? parsedAdv;
          for (final e in mfg.entries) {
            parsedAdv = JieliAdvPacket.parse(e.key, e.value);
            if (parsedAdv != null) break;
          }

          final isEw85 = JieliAdvPacket.isPotentialEw85(
            advName: advName,
            manufacturerData: mfg,
            serviceUuids: uuids,
          );

          final id = r.device.remoteId.str;
          final existing = discoveredDevices[id];
          if (isEw85 ||
              showAllBleDevices ||
              (r.rssi > -92 && advName.isNotEmpty) ||
              existing != null) {
            final item = DiscoveredEw85(
              device: r.device,
              name: advName.isNotEmpty
                  ? advName
                  : (existing?.name ?? 'BLE Device ($id)'),
              rssi: r.rssi,
              adv: parsedAdv ?? existing?.adv,
              lastSeen: DateTime.now(),
              isSystemPaired: existing?.isSystemPaired ?? false,
            );
            discoveredDevices[id] = item;
            changed = true;

            if (isEw85 && autoPopupEnabled) {
              _maybeShowDiscoveryPopup(item);
            }
          }
        }
        if (changed) notifyListeners();
      });

      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 12),
        androidScanMode: AndroidScanMode.lowLatency,
      );
    } catch (e) {
      statusError = 'Lỗi quét BLE: $e';
      _log('ERR', statusError!);
    } finally {
      if (phase == ConnectionPhase.scanning) {
        phase = ConnectionPhase.disconnected;
        notifyListeners();
      }
    }
  }

  void _maybeShowDiscoveryPopup(DiscoveredEw85 item) {
    if (phase == ConnectionPhase.connected &&
        _connectedDevice?.remoteId.str == item.device.remoteId.str) {
      if (item.adv != null) {
        state.leftBattery = item.adv!.leftBattery ?? state.leftBattery;
        state.rightBattery = item.adv!.rightBattery ?? state.rightBattery;
        state.caseBattery = item.adv!.caseBattery ?? state.caseBattery;
      }
      return;
    }

    final seq = item.adv?.seq ?? -1;
    final status = item.adv?.status ?? 1;
    if (status == 0) return;

    final now = DateTime.now();
    final sameDeviceRecently = _lastPopupDeviceId == item.device.remoteId.str &&
        _lastPopupShownAt != null &&
        now.difference(_lastPopupShownAt!).inSeconds < 25 &&
        seq == _lastPopupSeq;

    if (!sameDeviceRecently && item.rssi >= -78) {
      popupCandidate = item;
      _lastPopupDeviceId = item.device.remoteId.str;
      _lastPopupSeq = seq;
      _lastPopupShownAt = now;
      if (item.adv != null) {
        state.leftBattery = item.adv!.leftBattery ?? state.leftBattery;
        state.rightBattery = item.adv!.rightBattery ?? state.rightBattery;
        state.caseBattery = item.adv!.caseBattery ?? state.caseBattery;
      }
      isPopupVisible = true;
      _log('INFO', 'Pop-up phát hiện ${item.name} (${item.rssi} dBm)');
      notifyListeners();
    }
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    if (phase == ConnectionPhase.scanning) {
      phase = ConnectionPhase.disconnected;
      notifyListeners();
    }
  }

  Future<void> pairAndConnectAndroid(BluetoothDevice device) async {
    if (!Platform.isAndroid) return;
    try {
      _log('INFO', 'Đang yêu cầu Android pair (createBond)...');
      await device.createBond();
      _log('INFO', 'Đã gửi yêu cầu pair hệ thống');
    } catch (e) {
      _log('ERR', 'createBond: $e');
      statusError = 'Không thể ghép đôi Bluetooth: $e';
      notifyListeners();
    }
  }

  Future<void> connectToDevice(BluetoothDevice device, {String? displayName}) async {
    await stopScan();
    await disconnect(silent: true);

    statusError = null;
    phase = ConnectionPhase.connecting;
    if (displayName != null && displayName.isNotEmpty) {
      state.name = displayName;
    }
    notifyListeners();

    try {
      _log('INFO', 'Đang kết nối ${device.remoteId.str}...');
      await device.connect(
        timeout: const Duration(seconds: 15),
        autoConnect: false,
      );
      _connectedDevice = device;

      _connSub = device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected &&
            phase != ConnectionPhase.disconnected) {
          _handleUnexpectedDisconnect();
        }
      });

      if (Platform.isAndroid) {
        try {
          await device.requestMtu(512);
        } catch (e) {
          _log('INFO', 'MTU negotiation skipped: $e');
        }
      }

      final services = await device.discoverServices();
      _logServices(services);
      _findRcspCharacteristics(services);

      if (_writeChar == null || _notifyChar == null) {
        final foundUuids = services.map((s) => s.uuid.str).join(', ');
        throw Exception(
          'Không tìm thấy kênh điều khiển RCSP (AE00/AE01/AE02). '
          'Hãy ghép đôi Hoco EW85 trong Cài đặt Bluetooth trước nếu chưa pair. '
          'Services thấy được: [$foundUuids]',
        );
      }

      await _notifyChar!.setNotifyValue(true);
      _notifySub = _notifyChar!.onValueReceived.listen(_onBleData);

      phase = ConnectionPhase.authenticating;
      notifyListeners();

      await _runJieliAuth();

      phase = ConnectionPhase.connected;
      demoMode = false;
      _log('INFO', 'Đã kết nối & xác thực thành công với ${state.name}');
      notifyListeners();

      await refreshDeviceState();
      _startPolling();
    } catch (e) {
      statusError = 'Kết nối thất bại: $e';
      _log('ERR', statusError!);
      await disconnect(silent: true);
    }
  }

  void _logServices(List<BluetoothService> services) {
    for (final s in services) {
      final chars = s.characteristics
          .map((c) =>
              '${c.uuid.str}(W:${c.properties.write},WNR:${c.properties.writeWithoutResponse},N:${c.properties.notify})')
          .join(', ');
      _log('INFO', 'SVC ${s.uuid.str}: $chars');
    }
  }

  void _findRcspCharacteristics(List<BluetoothService> services) {
    _writeChar = null;
    _notifyChar = null;

    // 1. Standard JieLi RCSP (AE00 -> AE01/AE02)
    for (final s in services) {
      final uuid = s.uuid.str.toLowerCase();
      if (uuid.contains('ae00')) {
        for (final c in s.characteristics) {
          final cu = c.uuid.str.toLowerCase();
          if (cu.contains('ae01')) _writeChar = c;
          if (cu.contains('ae02')) _notifyChar = c;
        }
      }
    }

    // 2. Alternative vendor audio control services (AE30, FE00, FF00, FFE0)
    if (_writeChar == null || _notifyChar == null) {
      const preferredServices = ['ae30', 'fe00', 'ff00', 'ffe0', 'fd00'];
      for (final s in services) {
        final su = s.uuid.str.toLowerCase();
        if (preferredServices.any(su.contains)) {
          for (final c in s.characteristics) {
            if (_writeChar == null &&
                (c.properties.writeWithoutResponse || c.properties.write)) {
              _writeChar = c;
            }
            if (_notifyChar == null &&
                (c.properties.notify || c.properties.indicate)) {
              _notifyChar = c;
            }
          }
          if (_writeChar != null && _notifyChar != null) break;
        }
      }
    }

    // 3. Fallback: non-standard SIG services (skip 1800/1801)
    if (_writeChar == null || _notifyChar == null) {
      for (final s in services) {
        final su = s.uuid.str.toLowerCase();
        if (su.startsWith('00001800') || su.startsWith('00001801')) continue;
        for (final c in s.characteristics) {
          if (_writeChar == null &&
              (c.properties.writeWithoutResponse || c.properties.write)) {
            _writeChar = c;
          }
          if (_notifyChar == null &&
              (c.properties.notify || c.properties.indicate)) {
            _notifyChar = c;
          }
        }
      }
    }
  }

  Future<void> _runJieliAuth() async {
    _authCompleter = Completer<void>();
    _authPhase = 'reset';
    _authChallenge = JieliAuth.createChallenge();
    _log('TX', 'AUTH RESET: ${JieliRcspCodec.toHex(JieliAuth.resetPacket)}');

    try {
      await _writeRaw(JieliAuth.resetPacket);
    } catch (_) {}

    await Future.delayed(const Duration(milliseconds: 450));
    if (_authPhase == 'done' || _authCompleter?.isCompleted == true) return;

    _authPhase = 'verify_device';
    _log('TX', 'AUTH CHALLENGE: ${JieliRcspCodec.toHex(_authChallenge!)}');
    try {
      await _writeRaw(_authChallenge!);
    } catch (_) {}

    _authTimer = Timer(const Duration(milliseconds: 2500), () {
      if (_authCompleter != null && !_authCompleter!.isCompleted) {
        _log('INFO', 'Auth timeout — thử giao tiếp RCSP trực tiếp...');
        _authPhase = 'done';
        _authCompleter!.complete();
      }
    });

    await _authCompleter!.future;
  }

  void _onBleData(List<int> data) {
    if (data.isEmpty) return;
    _log('RX', JieliRcspCodec.toHex(data));

    if (_authPhase != 'done' && _authPhase != 'idle') {
      if (data[0] == 0x01 && data.length >= 17 && _authPhase == 'verify_device') {
        final resp = data.sublist(0, 17);
        if (JieliAuth.verifyResponse(_authChallenge!, resp)) {
          _authPhase = 'await_challenge';
          _writeRaw(JieliAuth.passPacket);
          _log('TX', 'AUTH PASS');
        } else {
          _log('ERR', 'Auth key khác mặc định — bỏ qua auth để thử RCSP trực tiếp');
          _authPhase = 'done';
          _authTimer?.cancel();
          if (_authCompleter != null && !_authCompleter!.isCompleted) {
            _authCompleter!.complete();
          }
        }
        return;
      } else if (data[0] == 0x00 &&
          data.length >= 17 &&
          _authPhase == 'await_challenge') {
        final reply = JieliAuth.encryptedChallenge(data.sublist(0, 17));
        _authPhase = 'await_pass';
        _writeRaw(reply);
        _log('TX', 'AUTH REPLY: ${JieliRcspCodec.toHex(reply)}');
        return;
      } else if (JieliAuth.isPassPacket(data) && _authPhase == 'await_pass') {
        _authPhase = 'done';
        _authTimer?.cancel();
        if (_authCompleter != null && !_authCompleter!.isCompleted) {
          _authCompleter!.complete();
        }
        return;
      }
    }

    final packets = _parser.feed(data);
    if (packets.isEmpty) return;
    for (final p in packets) {
      if (_authPhase != 'done' && p.opcode != 0x06) {
        _authPhase = 'done';
        _authTimer?.cancel();
        if (_authCompleter != null && !_authCompleter!.isCompleted) {
          _authCompleter!.complete();
        }
      }
      state.applyPacket(p);
    }
    notifyListeners();
  }

  Future<void> _writeRaw(List<int> bytes) async {
    if (_writeChar == null) return;
    final withoutResponse = _writeChar!.properties.writeWithoutResponse;
    await _writeChar!.write(bytes, withoutResponse: withoutResponse);
  }

  Future<void> sendFrame(Uint8List frame, {String? label}) async {
    _log('TX', '${label != null ? '[$label] ' : ''}${JieliRcspCodec.toHex(frame)}');
    if (demoMode && phase != ConnectionPhase.connected) {
      return;
    }
    if (_writeChar == null) {
      throw StateError('Chưa kết nối với Hoco EW85');
    }
    await _writeRaw(frame);
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (phase == ConnectionPhase.connected) {
        refreshDeviceState();
      }
    });
  }

  void _handleUnexpectedDisconnect() {
    _log('ERR', 'Tai nghe đã ngắt kết nối');
    disconnect(silent: true);
  }

  Future<void> disconnect({bool silent = false}) async {
    _pollTimer?.cancel();
    _authTimer?.cancel();
    _findTimer?.cancel();
    await _notifySub?.cancel();
    await _connSub?.cancel();
    _notifySub = null;
    _connSub = null;
    _writeChar = null;
    _notifyChar = null;
    _parser.clear();
    _authPhase = 'idle';
    isFindingLeft = false;
    isFindingRight = false;

    try {
      await _connectedDevice?.disconnect();
    } catch (_) {}
    _connectedDevice = null;

    if (!silent) {
      _log('INFO', 'Đã ngắt kết nối');
    }
    phase = ConnectionPhase.disconnected;
    notifyListeners();
  }

  // =========================================================================
  // Device Controls (RCSP + Demo)
  // =========================================================================

  Future<void> refreshDeviceState() async {
    if (demoMode && phase != ConnectionPhase.connected) {
      notifyListeners();
      return;
    }
    await sendFrame(_codec.getAdvInfo(), label: 'GetADV');
    await Future.delayed(const Duration(milliseconds: 120));
    await sendFrame(_codec.getSysInfo(), label: 'GetSys');
  }

  Future<void> setAncMode(AncMode mode) async {
    state.ancMode = mode;
    notifyListeners();
    if (useVendorAncFallback) {
      await sendFrame(_codec.vendorCustom(0xD7, mode.code),
          label: 'VendorANC:${mode.name}');
    } else {
      final detail = state.voiceDetails[mode.code];
      await sendFrame(_codec.setVoiceMode(mode, detail: detail),
          label: 'ANC:${mode.name}');
    }
  }

  Future<void> setAncGains(AncMode mode, int leftGain, int rightGain) async {
    final existing = state.voiceDetails[mode.code] ??
        VoiceModeDetail(
          mode: mode.code,
          leftMax: 100,
          rightMax: 100,
          leftCurrent: leftGain,
          rightCurrent: rightGain,
        );
    final updated = existing.copyWith(
      leftCurrent:
          leftGain.clamp(0, existing.leftMax > 0 ? existing.leftMax : 100),
      rightCurrent:
          rightGain.clamp(0, existing.rightMax > 0 ? existing.rightMax : 100),
    );
    state.ancMode = mode;
    state.voiceDetails[mode.code] = updated;
    notifyListeners();

    await sendFrame(_codec.setVoiceMode(mode, detail: updated),
        label: 'ANCGain(${updated.leftCurrent},${updated.rightCurrent})');
  }

  Future<void> applyEqPreset(EqPreset preset) async {
    state.eqPresetIndex = preset.id;
    state.eqGains = preset.id == 6
        ? List<int>.from(savedCustomEq)
        : List<int>.from(preset.gains);
    notifyListeners();
    await sendFrame(
      _codec.setEq(state.eqGains, modeId: preset.id, dynamic: state.dynamicEq),
      label: 'EQ:${preset.name}',
    );
  }

  Future<void> setEqBand(int index, int gainDb) async {
    if (index < 0 || index >= state.eqGains.length) return;
    state.eqPresetIndex = 6; // Custom
    state.eqGains[index] = gainDb.clamp(-12, 12);
    savedCustomEq = List<int>.from(state.eqGains);
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('custom_eq', savedCustomEq.join(','));

    await sendFrame(
      _codec.setEq(state.eqGains, modeId: 6, dynamic: state.dynamicEq),
      label: 'EQBand[$index]=$gainDb',
    );
  }

  Future<void> setGameMode(bool enabled) async {
    state.gameMode = enabled;
    state.workModeRaw = enabled ? 1 : 2;
    notifyListeners();
    await sendFrame(_codec.setWorkMode(state.workModeRaw),
        label: 'GameMode:$enabled');
  }

  Future<void> setSpatialAudio(bool enabled) async {
    state.spatialAudio = enabled;
    notifyListeners();
    await sendFrame(_codec.vendorCustom(0xA5, enabled ? 1 : 0),
        label: 'SpatialAudio:$enabled');
  }

  Future<void> setInEarDetection(bool enabled) async {
    state.inEarDetection = enabled;
    notifyListeners();
    await sendFrame(_codec.setInEarDetection(enabled),
        label: 'InEar:$enabled');
  }

  Future<void> setMicChannel(int channel) async {
    state.micChannel = channel;
    notifyListeners();
    await sendFrame(_codec.setMicChannel(channel), label: 'Mic:$channel');
  }

  Future<void> setKeyFunction(int ear, KeyAction action, KeyFunction fn) async {
    state.keyMappings['$ear-${action.code}'] = fn;
    notifyListeners();
    await sendFrame(_codec.setKeySetting(ear, action, fn),
        label: 'Key(E$ear,A${action.code}->${fn.code})');
  }

  Future<void> setLedSetting(LedScene scene, LedEffect effect) async {
    state.ledMappings[scene.code] = effect;
    notifyListeners();
    await sendFrame(_codec.setLedSetting(scene, effect),
        label: 'LED(S${scene.code}->E${effect.code})');
  }

  Future<void> setLanguage(String lang) async {
    state.language = lang;
    notifyListeners();
    await sendFrame(_codec.setLanguage(lang), label: 'Lang:$lang');
  }

  Future<void> renameDevice(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    state.name = trimmed;
    notifyListeners();
    await sendFrame(_codec.setDeviceName(trimmed), label: 'Rename:$trimmed');
  }

  Future<void> toggleFindEarbud({required int way}) async {
    final turningOn = (way == 1 && !isFindingLeft) ||
        (way == 2 && !isFindingRight) ||
        (way == 0 && !(isFindingLeft && isFindingRight));

    if (way == 0) {
      isFindingLeft = turningOn;
      isFindingRight = turningOn;
    } else if (way == 1) {
      isFindingLeft = turningOn;
    } else if (way == 2) {
      isFindingRight = turningOn;
    }
    notifyListeners();

    _findTimer?.cancel();
    if (turningOn) {
      _findTimer = Timer(const Duration(seconds: 15), () {
        isFindingLeft = false;
        isFindingRight = false;
        notifyListeners();
      });
    }

    await sendFrame(
      _codec.findEarbuds(enabled: turningOn, way: way, timeoutSec: 15),
      label: 'Find(way=$way,on=$turningOn)',
    );
  }

  Future<void> rebootEarbuds() async {
    await sendFrame(_codec.rebootDevice(), label: 'Reboot');
    if (!demoMode) {
      await disconnect(silent: true);
    }
  }

  Future<void> sendRawHex(String hexString) async {
    final cleaned = hexString.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (cleaned.isEmpty || cleaned.length.isOdd) {
      throw const FormatException('Chuỗi HEX không hợp lệ (cần số ký tự chẵn)');
    }
    final bytes = Uint8List(cleaned.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = int.parse(cleaned.substring(i * 2, i * 2 + 2), radix: 16);
    }
    await sendFrame(bytes, label: 'RAW');
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  void _log(String dir, String msg) {
    logs.insert(
      0,
      BleLogEntry(time: DateTime.now(), direction: dir, message: msg),
    );
    if (logs.length > 120) {
      logs.removeLast();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _authTimer?.cancel();
    _findTimer?.cancel();
    _scanSub?.cancel();
    _connSub?.cancel();
    _notifySub?.cancel();
    super.dispose();
  }
}
