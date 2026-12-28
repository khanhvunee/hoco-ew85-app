import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
  final String id;
  final String name;
  final int rssi;
  final JieliAdvPacket? adv;
  final DateTime lastSeen;
  final bool isSystemPaired;
  final bool isActiveAudio;
  final int mfgCompanyId;

  const DiscoveredEw85({
    required this.id,
    required this.name,
    required this.rssi,
    this.adv,
    required this.lastSeen,
    this.isSystemPaired = false,
    this.isActiveAudio = false,
    this.mfgCompanyId = 0,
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
  static const MethodChannel _method = MethodChannel('com.aether.audio/ble');
  static const EventChannel _events =
      EventChannel('com.aether.audio/ble_events');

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
  bool autoConnectEnabled = true;
  bool useVendorAncFallback = false;
  bool showAllBleDevices = true;
  bool isAutoConnecting = false;
  String? statusError;
  String? savedDeviceId;
  String? savedDeviceName;
  String? activeAudioRouteName;

  final Ew85DeviceState state = Ew85DeviceState(name: 'Chưa kết nối');
  final Map<String, DiscoveredEw85> discoveredDevices = {};
  DiscoveredEw85? popupCandidate;
  bool isPopupVisible = false;
  int _lastPopupSeq = -1;
  String? _lastPopupDeviceId;
  DateTime? _lastPopupShownAt;

  String? _connectedDeviceId;
  StreamSubscription<dynamic>? _eventSub;
  Timer? _scanTimer;
  Timer? _pollTimer;
  Timer? _findTimer;
  Completer<void>? _connectCompleter;
  bool _autoConnectOnMatch = false;
  bool _autoTriggered = false;
  bool _silentConnect = false;

  // Auth state
  Uint8List? _authChallenge;
  String _authPhase = 'idle';
  Timer? _authTimer;
  Completer<void>? _authCompleter;

  // Finding state
  bool isFindingLeft = false;
  bool isFindingRight = false;

  List<int> savedCustomEq = List<int>.filled(10, 0);

  Ew85Controller() {
    _init();
  }

  bool get isReady => demoMode || phase == ConnectionPhase.connected;
  String? get connectedDeviceId => _connectedDeviceId;

  Future<void> _init() async {
    _eventSub = _events.receiveBroadcastStream().listen(
      _onNativeEvent,
      onError: (Object err) => _log('ERR', 'Native stream: $err'),
    );
    await _loadPrefs();
    if (!demoMode && autoConnectEnabled) {
      await autoConnectOnLaunch();
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    autoPopupEnabled = prefs.getBool('auto_popup') ?? true;
    autoConnectEnabled = prefs.getBool('auto_connect') ?? true;
    demoMode = prefs.getBool('demo_mode') ?? false;
    useVendorAncFallback = prefs.getBool('vendor_anc') ?? false;
    savedDeviceId = prefs.getString('saved_device_id');
    savedDeviceName = prefs.getString('saved_device_name');
    if (savedDeviceName != null && savedDeviceName!.isNotEmpty) {
      state.name = savedDeviceName!;
    }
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

  Future<void> _savePairedDevice(String id, String name) async {
    savedDeviceId = id;
    savedDeviceName = name;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saved_device_id', id);
    await prefs.setString('saved_device_name', name);
  }

  Future<void> forgetSavedDevice() async {
    savedDeviceId = null;
    savedDeviceName = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_device_id');
    await prefs.remove('saved_device_name');
    await disconnect();
    state.name = 'Chưa kết nối';
    notifyListeners();
  }

  void _populateDemoState() {
    state.name = savedDeviceName ?? 'Earbuds Pro';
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
      _log('INFO', 'Đã bật chế độ Demo');
    } else {
      state.name = savedDeviceName ?? 'Chưa kết nối';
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

  Future<void> setAutoConnect(bool enabled) async {
    autoConnectEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_connect', enabled);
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

      final ok = (scanOk && connectOk) || locOk;
      if (!ok) {
        statusError =
            'Vui lòng cấp quyền Bluetooth (Thiết bị lân cận) và Vị trí trong Cài đặt.';
        _log('ERR', statusError!);
        notifyListeners();
      }
      return ok;
    }
    return true;
  }

  Future<String> _waitAdapterReady() async {
    for (var i = 0; i < 12; i++) {
      final st =
          await _method.invokeMethod<String>('getAdapterState') ?? 'unknown';
      if (st != 'unknown') return st;
      await Future.delayed(const Duration(milliseconds: 250));
    }
    return await _method.invokeMethod<String>('getAdapterState') ?? 'unknown';
  }

  Future<void> onAppResumed() async {
    if (!demoMode &&
        autoConnectEnabled &&
        phase == ConnectionPhase.disconnected &&
        !isAutoConnecting) {
      await autoConnectOnLaunch();
    }
  }

  Future<void> autoConnectOnLaunch() async {
    if (phase == ConnectionPhase.connected || isAutoConnecting) return;
    isAutoConnecting = true;
    notifyListeners();

    try {
      final granted = await ensurePermissions();
      if (!granted) return;

      final st = await _waitAdapterReady();
      if (st != 'on') return;

      // 1. Detect whichever Bluetooth device is currently playing audio
      try {
        final active =
            await _method.invokeMapMethod<String, dynamic>('getActiveAudioDevice');
        if (active != null) {
          final aName = active['name'] as String? ?? '';
          final aId = active['id'] as String? ?? '';
          if (aName.isNotEmpty) activeAudioRouteName = aName;
          _log('INFO', 'Đang phát âm thanh qua: $aName ($aId)');
          // On Android aId is the Bluetooth MAC address -> connect immediately!
          if (Platform.isAndroid && aId.contains(':')) {
            await connectToDeviceId(aId, displayName: aName, silentOnFail: true);
            if (phase == ConnectionPhase.connected) return;
          }
        }
      } catch (_) {}

      if (savedDeviceId != null && savedDeviceId!.isNotEmpty) {
        _log('INFO', 'Tự kết nối thiết bị đã lưu: $savedDeviceId');
        await connectToDeviceId(
          savedDeviceId!,
          displayName: savedDeviceName,
          silentOnFail: true,
        );
        if (phase == ConnectionPhase.connected) return;
      }

      await startScan(autoConnectMatch: true, scanSeconds: 8);
    } finally {
      isAutoConnecting = false;
      notifyListeners();
    }
  }

  Future<void> startScan({
    bool autoConnectMatch = false,
    int scanSeconds = 12,
  }) async {
    statusError = null;
    final granted = await ensurePermissions();
    if (!granted) return;

    try {
      activeAudioRouteName =
          await _method.invokeMethod<String>('getAudioRouteName');
      final adapterState = await _waitAdapterReady();
      if (adapterState == 'unauthorized') {
        statusError =
            'App chưa được cấp quyền Bluetooth. Vào Cài đặt → Quyền riêng tư → Bluetooth để bật.';
        _log('ERR', statusError!);
        notifyListeners();
        return;
      }
      if (adapterState == 'off') {
        statusError = 'Bluetooth đang tắt. Hãy bật Bluetooth rồi thử lại.';
        _log('ERR', statusError!);
        notifyListeners();
        return;
      }

      if (phase == ConnectionPhase.disconnected) {
        phase = ConnectionPhase.scanning;
      }
      _autoConnectOnMatch = autoConnectMatch;
      _autoTriggered = false;
      discoveredDevices.clear();
      notifyListeners();

      await _method.invokeMethod('startScan');
      _scanTimer?.cancel();
      _scanTimer = Timer(Duration(seconds: scanSeconds), stopScan);
    } catch (e) {
      statusError = 'Lỗi quét Bluetooth: $e';
      _log('ERR', statusError!);
      if (phase == ConnectionPhase.scanning) {
        phase = ConnectionPhase.disconnected;
        notifyListeners();
      }
    }
  }

  Future<void> stopScan() async {
    _scanTimer?.cancel();
    try {
      await _method.invokeMethod('stopScan');
    } catch (_) {}
    if (phase == ConnectionPhase.scanning) {
      phase = ConnectionPhase.disconnected;
      notifyListeners();
    }
  }

  Future<void> pairAndConnect(String id, {String? displayName}) async {
    await stopScan();
    await _method.invokeMethod('pair', {'id': id});
    await _awaitConnectionFlow(id, displayName: displayName, silentOnFail: false);
  }

  Future<void> connectToDeviceId(
    String id, {
    String? displayName,
    bool silentOnFail = false,
  }) async {
    await stopScan();
    await _method.invokeMethod('connect', {'id': id});
    await _awaitConnectionFlow(id, displayName: displayName, silentOnFail: silentOnFail);
  }

  Future<void> _awaitConnectionFlow(
    String id, {
    String? displayName,
    required bool silentOnFail,
  }) async {
    statusError = null;
    _silentConnect = silentOnFail;
    phase = ConnectionPhase.connecting;
    if (displayName != null && displayName.isNotEmpty) {
      state.name = displayName;
    }
    notifyListeners();

    _connectCompleter = Completer<void>();
    Timer(const Duration(seconds: 12), () {
      if (_connectCompleter != null && !_connectCompleter!.isCompleted) {
        _connectCompleter!.completeError(TimeoutException('Hết thời gian kết nối'));
      }
    });

    try {
      await _connectCompleter!.future;
    } catch (e) {
      if (!silentOnFail) {
        statusError = 'Kết nối thất bại: $e';
      }
      _log('ERR', 'Connect timeout/fail: $e');
      await disconnect(silent: true);
    }
  }

  void _onNativeEvent(dynamic raw) {
    if (raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    final type = map['type'] as String?;

    switch (type) {
      case 'audioRoute':
        final routeName = map['name'] as String? ?? '';
        activeAudioRouteName = routeName.isNotEmpty ? routeName : null;
        if (routeName.isNotEmpty &&
            phase == ConnectionPhase.disconnected &&
            autoConnectEnabled &&
            !demoMode) {
          _log('INFO', 'Phát hiện âm thanh qua $routeName — tự động kết nối...');
          autoConnectOnLaunch();
        }
        notifyListeners();
        break;

      case 'adapterState':
        final st = map['state'] as String? ?? 'unknown';
        _log('INFO', 'Bluetooth state: $st');
        break;

      case 'deviceFound':
        _handleDeviceFound(map);
        break;

      case 'connected':
        _handleNativeConnected(map);
        break;

      case 'data':
        final bytes = (map['bytes'] as List?)?.cast<int>() ?? const <int>[];
        if (bytes.isNotEmpty) _onBleData(bytes);
        break;

      case 'disconnected':
        final msg = map['message'] as String? ?? '';
        if (_connectCompleter != null && !_connectCompleter!.isCompleted) {
          _connectCompleter!.completeError(Exception(msg.isNotEmpty ? msg : 'Ngắt kết nối'));
        }
        if (phase != ConnectionPhase.disconnected) {
          _log('ERR', 'Ngắt kết nối${msg.isNotEmpty ? ': $msg' : ''}');
          disconnect(silent: true);
        }
        break;

      case 'error':
        final msg = map['message'] as String? ?? 'Lỗi Bluetooth';
        _log('ERR', msg);
        if (!_silentConnect) {
          statusError = msg;
        }
        if (_connectCompleter != null && !_connectCompleter!.isCompleted) {
          _connectCompleter!.completeError(Exception(msg));
        }
        notifyListeners();
        break;
    }
  }

  void _handleDeviceFound(Map<String, dynamic> map) {
    final id = map['id'] as String? ?? '';
    if (id.isEmpty) return;
    final advName = map['name'] as String? ?? '';
    final rssi = (map['rssi'] as num?)?.toInt() ?? -60;
    final paired = map['paired'] as bool? ?? false;
    final isActiveAudio = map['isActiveAudio'] as bool? ?? false;
    final companyId = (map['mfgCompanyId'] as num?)?.toInt() ?? 0;
    final mfgBytes = (map['mfgBytes'] as List?)?.cast<int>() ?? const <int>[];
    final uuids = (map['serviceUuids'] as List?)?.cast<String>() ?? const <String>[];

    JieliAdvPacket? parsedAdv;
    if (mfgBytes.isNotEmpty) {
      parsedAdv = JieliAdvPacket.parse(companyId, mfgBytes);
    }

    final isEw85 = JieliAdvPacket.isPotentialEw85(
      advName: advName,
      manufacturerData: mfgBytes.isNotEmpty ? {companyId: mfgBytes} : const {},
      serviceUuids: uuids,
    );

    final existing = discoveredDevices[id];
    if (isEw85 ||
        paired ||
        isActiveAudio ||
        showAllBleDevices ||
        (rssi > -92 && advName.isNotEmpty) ||
        existing != null) {
      final resolvedName = advName.isNotEmpty
          ? advName
          : (existing?.name ??
              (paired
                  ? 'Đã ghép đôi ($id)'
                  : (parsedAdv != null
                      ? (parsedAdv.isAppleProximitySpoof
                          ? 'Earbuds Pop-up (0x004C)'
                          : 'JieLi TWS (0x${companyId.toRadixString(16).toUpperCase()})')
                      : 'BLE (${id.length > 8 ? id.substring(0, 8) : id})')));

      final item = DiscoveredEw85(
        id: id,
        name: resolvedName,
        rssi: rssi,
        adv: parsedAdv ?? existing?.adv,
        lastSeen: DateTime.now(),
        isSystemPaired: paired || (existing?.isSystemPaired ?? false),
        isActiveAudio: isActiveAudio || (existing?.isActiveAudio ?? false),
        mfgCompanyId: companyId != 0 ? companyId : (existing?.mfgCompanyId ?? 0),
      );
      discoveredDevices[id] = item;

      bool nameMatchesAudio = false;
      if (activeAudioRouteName != null &&
          activeAudioRouteName!.isNotEmpty &&
          advName.isNotEmpty) {
        final aLower = activeAudioRouteName!.toLowerCase();
        final nLower = advName.toLowerCase();
        nameMatchesAudio = nLower == aLower ||
            (nLower.length >= 4 && aLower.contains(nLower)) ||
            (aLower.length >= 4 && nLower.contains(aLower));
      }

      final matchesAudioRoute = isActiveAudio || nameMatchesAudio;

      if (_autoConnectOnMatch &&
          !_autoTriggered &&
          phase != ConnectionPhase.connected &&
          (matchesAudioRoute || id == savedDeviceId || isEw85)) {
        _autoTriggered = true;
        connectToDeviceId(id, displayName: item.name, silentOnFail: true);
        return;
      }

      if (isEw85 && autoPopupEnabled && !_autoConnectOnMatch) {
        _maybeShowDiscoveryPopup(item);
      }
      notifyListeners();
    }
  }

  Future<void> _handleNativeConnected(Map<String, dynamic> map) async {
    final id = map['id'] as String? ?? '';
    final name = map['name'] as String? ?? '';
    final transport = map['transport'] as String? ?? 'BLE';
    final svcs = (map['services'] as List?)?.cast<String>() ?? const <String>[];

    _connectedDeviceId = id;
    if (name.isNotEmpty) state.name = name;
    for (final s in svcs) {
      _log('INFO', 'SVC $s');
    }
    _log('INFO', 'Đã mở kênh $transport tới $id');

    if (_connectCompleter != null && !_connectCompleter!.isCompleted) {
      _connectCompleter!.complete();
    }

    phase = ConnectionPhase.authenticating;
    notifyListeners();

    await _runJieliAuth();

    phase = ConnectionPhase.connected;
    demoMode = false;
    await _savePairedDevice(id, state.name);
    _log('INFO', 'Sẵn sàng điều khiển ${state.name}');
    notifyListeners();

    await refreshDeviceState();
    _startPolling();
  }

  void _maybeShowDiscoveryPopup(DiscoveredEw85 item) {
    if (phase == ConnectionPhase.connected && _connectedDeviceId == item.id) {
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
    final sameDeviceRecently = _lastPopupDeviceId == item.id &&
        _lastPopupShownAt != null &&
        now.difference(_lastPopupShownAt!).inSeconds < 25 &&
        seq == _lastPopupSeq;

    if (!sameDeviceRecently && item.rssi >= -78) {
      popupCandidate = item;
      _lastPopupDeviceId = item.id;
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
          _log('ERR', 'Auth key khác mặc định — thử RCSP trực tiếp');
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
    await _method.invokeMethod('write', {'bytes': bytes});
  }

  Future<void> sendFrame(Uint8List frame, {String? label}) async {
    _log('TX', '${label != null ? '[$label] ' : ''}${JieliRcspCodec.toHex(frame)}');
    if (demoMode && phase != ConnectionPhase.connected) {
      return;
    }
    if (phase != ConnectionPhase.connected) {
      throw StateError('Chưa kết nối với tai nghe');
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

  Future<void> disconnect({bool silent = false}) async {
    _pollTimer?.cancel();
    _authTimer?.cancel();
    _findTimer?.cancel();
    _parser.clear();
    _authPhase = 'idle';
    _connectedDeviceId = null;
    isFindingLeft = false;
    isFindingRight = false;

    try {
      await _method.invokeMethod('disconnect');
    } catch (_) {}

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
    state.eqPresetIndex = 6;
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
    _scanTimer?.cancel();
    _pollTimer?.cancel();
    _authTimer?.cancel();
    _findTimer?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}
