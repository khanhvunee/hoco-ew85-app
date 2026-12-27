import 'dart:convert';
import 'dart:typed_data';

/// Standard JieLi RCSP BLE GATT UUIDs.
class JieliUuids {
  static const String serviceAe00 = '0000ae00-0000-1000-8000-00805f9b34fb';
  static const String writeAe01 = '0000ae01-0000-1000-8000-00805f9b34fb';
  static const String notifyAe02 = '0000ae02-0000-1000-8000-00805f9b34fb';
}

/// RCSP command opcodes.
class RcspOpcode {
  static const int data = 0x01;
  static const int getFeatureMap = 0x02;
  static const int getTargetInfo = 0x03;
  static const int getSysInfo = 0x07;
  static const int setSysInfo = 0x08;
  static const int sysInfoAutoUpdate = 0x09;
  static const int searchDev = 0x19;
  static const int advSettings = 0xC0;
  static const int advGetInfo = 0xC1;
  static const int advDeviceNotify = 0xC2;
  static const int advRequestOp = 0xC4;
  static const int settingsMtu = 0xD1;
  static const int getLowLatency = 0xD5;
  static const int rebootDevice = 0xE7;
  static const int notifyAppInfo = 0xE8;
  static const int custom = 0xF0;
  static const int extraCustom = 0xFF;
}

/// ADV LTV attribute types (`0xC0` / `0xC1`).
class AdvAttr {
  static const int battery = 0x00;
  static const int deviceName = 0x01;
  static const int keySettings = 0x02;
  static const int ledSettings = 0x03;
  static const int micChannel = 0x04;
  static const int workMode = 0x05;
  static const int productMsg = 0x06;
  static const int connectedTime = 0x07;
  static const int inEarDetect = 0x08;
  static const int language = 0x09;
  static const int ancModeList = 0x0A;
}

/// System info attributes (`0x07` / `0x08` with functionId = `0xFF`).
class SysAttr {
  static const int eqValue = 4;
  static const int eqPreset = 12;
  static const int currentVoiceMode = 13;
  static const int allVoiceModes = 14;
  static const int eqGet = 16;
}

/// Earbud ANC / Noise control modes.
enum AncMode {
  normal(0, 'Bình thường', 'Tắt chống ồn'),
  anc(1, 'Chống ồn (ANC)', 'Khử tiếng ồn chủ động'),
  transparency(2, 'Xuyên âm', 'Nghe âm thanh xung quanh');

  final int code;
  final String label;
  final String description;
  const AncMode(this.code, this.label, this.description);

  static AncMode fromCode(int code) {
    return AncMode.values.firstWhere(
      (m) => m.code == code,
      orElse: () => AncMode.normal,
    );
  }
}

/// Touch gesture actions supported by JieLi TWS earbuds.
enum KeyAction {
  singleTap(1, 'Chạm 1 lần'),
  doubleTap(2, 'Chạm 2 lần'),
  tripleTap(3, 'Chạm 3 lần'),
  longPress(4, 'Nhấn giữ');

  final int code;
  final String label;
  const KeyAction(this.code, this.label);
}

/// Functions assignable to earbud touch gestures.
enum KeyFunction {
  none(0, 'Không có'),
  powerOn(1, 'Bật nguồn'),
  powerOff(2, 'Tắt nguồn'),
  previousTrack(3, 'Bài trước'),
  nextTrack(4, 'Bài tiếp theo'),
  playPause(5, 'Phát / Tạm dừng'),
  answerHangup(6, 'Nghe / Cúp máy'),
  rejectCall(7, 'Từ chối cuộc gọi'),
  callBack(8, 'Gọi lại số gần nhất'),
  volumeUp(9, 'Tăng âm lượng'),
  volumeDown(10, 'Giảm âm lượng'),
  voiceAssistant(11, 'Trợ lý ảo (Siri / Google)'),
  ancCycle(12, 'Chuyển chế độ ANC');

  final int code;
  final String label;
  const KeyFunction(this.code, this.label);

  static KeyFunction fromCode(int code) {
    return KeyFunction.values.firstWhere(
      (f) => f.code == code,
      orElse: () => KeyFunction.none,
    );
  }
}

/// LED lighting scene types.
enum LedScene {
  notPaired(1, 'Chưa ghép đôi'),
  disconnected(2, 'Mất kết nối'),
  connected(3, 'Đã kết nối'),
  musicPlaying(4, 'Đang phát nhạc'),
  musicPaused(5, 'Tạm dừng nhạc');

  final int code;
  final String label;
  const LedScene(this.code, this.label);
}

/// LED lighting effects.
enum LedEffect {
  allOff(0, 'Tắt đèn'),
  solidRed(1, 'Đỏ sáng liên tục'),
  solidBlue(2, 'Xanh sáng liên tục'),
  redBreathing(3, 'Đỏ nhịp thở'),
  blueBreathing(4, 'Xanh nhịp thở'),
  redBlueFast(5, 'Đỏ/Xanh nháy nhanh'),
  redBlueSlow(6, 'Đỏ/Xanh nháy chậm');

  final int code;
  final String label;
  const LedEffect(this.code, this.label);

  static LedEffect fromCode(int code) {
    return LedEffect.values.firstWhere(
      (e) => e.code == code,
      orElse: () => LedEffect.allOff,
    );
  }
}

class RcspPacket {
  final int flags;
  final int opcode;
  final int sn;
  final Uint8List payload;
  final int? status;

  const RcspPacket({
    required this.flags,
    required this.opcode,
    required this.sn,
    required this.payload,
    this.status,
  });

  bool get isCommand => (flags & 0x80) != 0;
  bool get isSuccess => status == null || status == 0;
}

class VoiceModeDetail {
  final int mode;
  final int leftMax;
  final int rightMax;
  final int leftCurrent;
  final int rightCurrent;

  const VoiceModeDetail({
    required this.mode,
    required this.leftMax,
    required this.rightMax,
    required this.leftCurrent,
    required this.rightCurrent,
  });

  Uint8List toBytes() {
    final bd = ByteData(9);
    bd.setUint8(0, mode);
    bd.setUint16(1, leftMax, Endian.big);
    bd.setUint16(3, rightMax, Endian.big);
    bd.setUint16(5, leftCurrent, Endian.big);
    bd.setUint16(7, rightCurrent, Endian.big);
    return bd.buffer.asUint8List();
  }

  static VoiceModeDetail? fromBytes(List<int> data) {
    if (data.length < 9) return null;
    final bd = ByteData.sublistView(Uint8List.fromList(data));
    return VoiceModeDetail(
      mode: bd.getUint8(0),
      leftMax: bd.getUint16(1, Endian.big),
      rightMax: bd.getUint16(3, Endian.big),
      leftCurrent: bd.getUint16(5, Endian.big),
      rightCurrent: bd.getUint16(7, Endian.big),
    );
  }

  VoiceModeDetail copyWith({int? leftCurrent, int? rightCurrent}) {
    return VoiceModeDetail(
      mode: mode,
      leftMax: leftMax,
      rightMax: rightMax,
      leftCurrent: leftCurrent ?? this.leftCurrent,
      rightCurrent: rightCurrent ?? this.rightCurrent,
    );
  }
}

class BatterySlot {
  final int level;
  final bool isCharging;

  const BatterySlot({required this.level, required this.isCharging});
}

class LtvEntry {
  final int type;
  final Uint8List value;
  const LtvEntry(this.type, this.value);
}

/// Decodes fragmented RCSP frames from BLE notifications.
class RcspStreamParser {
  static const List<int> header = [0xFE, 0xDC, 0xBA];
  final List<int> _buffer = [];

  List<RcspPacket> feed(List<int> chunk) {
    _buffer.addAll(chunk);
    final packets = <RcspPacket>[];

    while (true) {
      final start = _findHeader();
      if (start < 0) {
        if (_buffer.length > 2) {
          _buffer.removeRange(0, _buffer.length - 2);
        }
        break;
      }
      if (start > 0) {
        _buffer.removeRange(0, start);
      }
      if (_buffer.length < 7) break;

      final flags = _buffer[3];
      final opcode = _buffer[4];
      final size = (_buffer[5] << 8) | _buffer[6];
      final minLen = (flags & 0x80) != 0 ? 1 : 2;
      if (size > 4096 || size < minLen) {
        _buffer.removeAt(0);
        continue;
      }
      if (_buffer.length < size + 8) break;
      if (_buffer[size + 7] != 0xEF) {
        _buffer.removeAt(0);
        continue;
      }

      final rawPayload = Uint8List.fromList(_buffer.sublist(7, 7 + size));
      if ((flags & 0x80) != 0) {
        packets.add(RcspPacket(
          flags: flags,
          opcode: opcode,
          sn: rawPayload[0],
          payload: Uint8List.sublistView(rawPayload, 1),
        ));
      } else {
        packets.add(RcspPacket(
          flags: flags,
          opcode: opcode,
          status: rawPayload[0],
          sn: rawPayload[1],
          payload: Uint8List.sublistView(rawPayload, 2),
        ));
      }
      _buffer.removeRange(0, size + 8);
    }

    return packets;
  }

  int _findHeader() {
    for (var i = 0; i <= _buffer.length - 3; i++) {
      if (_buffer[i] == 0xFE &&
          _buffer[i + 1] == 0xDC &&
          _buffer[i + 2] == 0xBA) {
        return i;
      }
    }
    return -1;
  }

  void clear() => _buffer.clear();
}

/// Encodes and builds RCSP commands for JieLi AC7003 / Hoco EW85.
class JieliRcspCodec {
  int _sn = 0;

  int nextSn() {
    _sn = (_sn + 1) & 0xFF;
    if (_sn == 0) _sn = 1;
    return _sn;
  }

  Uint8List encodeCommand(int opcode, List<int> param,
      {bool needResponse = true, int? customSn}) {
    final sn = customSn ?? nextSn();
    final flags = needResponse ? 0xC0 : 0x80;
    final payload = [sn, ...param];
    final len = payload.length;
    return Uint8List.fromList([
      0xFE,
      0xDC,
      0xBA,
      flags,
      opcode & 0xFF,
      (len >> 8) & 0xFF,
      len & 0xFF,
      ...payload,
      0xEF,
    ]);
  }

  static Uint8List packLtv(int type, List<int> data) {
    if (data.length > 254) {
      throw ArgumentError('LTV payload exceeds 254 bytes');
    }
    return Uint8List.fromList([data.length + 1, type & 0xFF, ...data]);
  }

  static List<LtvEntry> parseLtvList(List<int> data) {
    final entries = <LtvEntry>[];
    var idx = 0;
    while (idx < data.length) {
      final size = data[idx];
      if (size < 1 || idx + size + 1 > data.length) break;
      final type = data[idx + 1];
      final val = Uint8List.fromList(data.sublist(idx + 2, idx + size + 1));
      entries.add(LtvEntry(type, val));
      idx += size + 1;
    }
    return entries;
  }

  /// Read all ADV attributes: battery, name, key map, LED, mic, work mode, ANC list.
  Uint8List getAdvInfo({int mask = 0xFFFFFFFF}) {
    final bd = ByteData(4)..setUint32(0, mask, Endian.big);
    return encodeCommand(RcspOpcode.advGetInfo, bd.buffer.asUint8List());
  }

  /// Query target device info / firmware version / capabilities.
  Uint8List getTargetInfo({int mask = 0xFFFFFFFF}) {
    final bd = ByteData(4)..setUint32(0, mask, Endian.big);
    return encodeCommand(RcspOpcode.getTargetInfo, bd.buffer.asUint8List());
  }

  /// Query system info (EQ, EQ preset, current ANC mode, all ANC modes).
  Uint8List getSysInfo({
    int mask = (1 << SysAttr.eqValue) |
        (1 << SysAttr.eqPreset) |
        (1 << SysAttr.currentVoiceMode) |
        (1 << SysAttr.allVoiceModes),
  }) {
    final bd = ByteData(4)..setUint32(0, mask, Endian.big);
    return encodeCommand(RcspOpcode.getSysInfo, [0xFF, ...bd.buffer.asUint8List()]);
  }

  Uint8List setSysInfo(int attr, List<int> data) {
    return encodeCommand(RcspOpcode.setSysInfo, [0xFF, ...packLtv(attr, data)]);
  }

  /// Set ANC / Transparency / Normal mode (with left/right gains if supported).
  Uint8List setVoiceMode(AncMode mode, {VoiceModeDetail? detail}) {
    final payload = detail != null
        ? VoiceModeDetail(
            mode: mode.code,
            leftMax: detail.leftMax,
            rightMax: detail.rightMax,
            leftCurrent: detail.leftCurrent,
            rightCurrent: detail.rightCurrent,
          ).toBytes()
        : Uint8List.fromList([mode.code, 0, 0, 0, 0, 0, 0, 0, 0]);
    return setSysInfo(SysAttr.currentVoiceMode, payload);
  }

  /// Set 10-band EQ gains (-12..+12 dB) with preset mode ID (0..6).
  Uint8List setEq(List<int> gains, {int modeId = 6, bool dynamic = true}) {
    final clamped = gains.map((g) => g.clamp(-12, 12) & 0xFF).toList();
    final header = dynamic
        ? [0x80 | (modeId & 0x7F), clamped.length]
        : [modeId & 0x7F];
    return setSysInfo(SysAttr.eqValue, [...header, ...clamped]);
  }

  /// Game / Low Latency mode (`0xC0` LTV type 5).
  Uint8List setWorkMode(int mode) {
    return encodeCommand(RcspOpcode.advSettings, packLtv(AdvAttr.workMode, [mode]));
  }

  /// Rename Bluetooth device (`0xC0` LTV type 1).
  Uint8List setDeviceName(String name) {
    final bytes = utf8.encode(name.trim());
    if (bytes.isEmpty || bytes.length > 32) {
      throw ArgumentError('Tên thiết bị phải từ 1–32 byte UTF-8');
    }
    return encodeCommand(RcspOpcode.advSettings, packLtv(AdvAttr.deviceName, bytes));
  }

  /// Configure earbud touch control (`0xC0` LTV type 2).
  /// [ear]: 1 = Left, 2 = Right.
  Uint8List setKeySetting(int ear, KeyAction action, KeyFunction fn) {
    return encodeCommand(
      RcspOpcode.advSettings,
      packLtv(AdvAttr.keySettings, [ear, action.code, fn.code]),
    );
  }

  /// Configure LED indicator (`0xC0` LTV type 3).
  Uint8List setLedSetting(LedScene scene, LedEffect effect) {
    return encodeCommand(
      RcspOpcode.advSettings,
      packLtv(AdvAttr.ledSettings, [scene.code, effect.code]),
    );
  }

  /// Configure Mic Channel (`0xC0` LTV type 4: 1=Auto, 2=Left, 3=Right).
  Uint8List setMicChannel(int channel) {
    return encodeCommand(
      RcspOpcode.advSettings,
      packLtv(AdvAttr.micChannel, [channel]),
    );
  }

  /// Configure In-Ear Detection (`0xC0` LTV type 8: 1=Off, 2=On).
  Uint8List setInEarDetection(bool enabled) {
    return encodeCommand(
      RcspOpcode.advSettings,
      packLtv(AdvAttr.inEarDetect, [enabled ? 2 : 1]),
    );
  }

  /// Configure Prompt Language (`0xC0` LTV type 9: 'en' or 'zh').
  Uint8List setLanguage(String code) {
    return encodeCommand(
      RcspOpcode.advSettings,
      packLtv(AdvAttr.language, utf8.encode(code)),
    );
  }

  /// Find earbuds (`0x19`). [way]: 0 = both, 1 = left, 2 = right.
  Uint8List findEarbuds({required bool enabled, int way = 0, int timeoutSec = 15}) {
    return encodeCommand(RcspOpcode.searchDev, [
      0x01,
      enabled ? 0x01 : 0x00,
      0x00,
      enabled ? timeoutSec.clamp(1, 255) : 0x00,
      way & 0xFF,
      0x01,
    ]);
  }

  /// Query low latency status (`0xD5`).
  Uint8List getLowLatency() {
    return encodeCommand(RcspOpcode.getLowLatency, []);
  }

  /// Reboot earbuds (`0xE7`).
  Uint8List rebootDevice() {
    return encodeCommand(RcspOpcode.rebootDevice, [0x00]);
  }

  /// Vendor custom frame inside `0xF0` (`AA F0 cmd val (cmd+1) 55`).
  Uint8List vendorCustom(int command, int value) {
    return encodeCommand(RcspOpcode.custom, [
      0xAA,
      0xF0,
      command & 0xFF,
      value & 0xFF,
      (command + 1) & 0xFF,
      0x55,
    ]);
  }

  static String toHex(List<int> bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');
  }
}

/// Complete mutable/immutable snapshot of the Hoco EW85 state.
class Ew85DeviceState {
  String name;
  BatterySlot? leftBattery;
  BatterySlot? rightBattery;
  BatterySlot? caseBattery;
  AncMode ancMode;
  Set<int> supportedAncModes;
  Map<int, VoiceModeDetail> voiceDetails;
  List<int> eqGains;
  int eqPresetIndex;
  bool dynamicEq;
  bool gameMode;
  int workModeRaw;
  int micChannel; // 1: Auto, 2: Left, 3: Right
  bool inEarDetection;
  bool spatialAudio;
  String language;
  int? vid;
  int? pid;
  int? uid;

  /// Key map: key is `"$ear-$actionCode"`, value is KeyFunction.
  Map<String, KeyFunction> keyMappings;

  /// LED map: key is sceneCode, value is LedEffect.
  Map<int, LedEffect> ledMappings;

  Ew85DeviceState({
    this.name = 'Hoco EW85',
    this.leftBattery,
    this.rightBattery,
    this.caseBattery,
    this.ancMode = AncMode.normal,
    Set<int>? supportedAncModes,
    Map<int, VoiceModeDetail>? voiceDetails,
    List<int>? eqGains,
    this.eqPresetIndex = 0,
    this.dynamicEq = true,
    this.gameMode = false,
    this.workModeRaw = 1,
    this.micChannel = 1,
    this.inEarDetection = false,
    this.spatialAudio = false,
    this.language = 'en',
    this.vid,
    this.pid,
    this.uid,
    Map<String, KeyFunction>? keyMappings,
    Map<int, LedEffect>? ledMappings,
  })  : supportedAncModes = supportedAncModes ?? {0, 1, 2},
        voiceDetails = voiceDetails ??
            {
              0: const VoiceModeDetail(
                  mode: 0, leftMax: 0, rightMax: 0, leftCurrent: 0, rightCurrent: 0),
              1: const VoiceModeDetail(
                  mode: 1, leftMax: 100, rightMax: 100, leftCurrent: 80, rightCurrent: 80),
              2: const VoiceModeDetail(
                  mode: 2, leftMax: 100, rightMax: 100, leftCurrent: 70, rightCurrent: 70),
            },
        eqGains = eqGains ?? List<int>.filled(10, 0),
        keyMappings = keyMappings ?? _defaultKeyMap(),
        ledMappings = ledMappings ?? _defaultLedMap();

  static Map<String, KeyFunction> _defaultKeyMap() => {
        '1-1': KeyFunction.playPause,
        '2-1': KeyFunction.playPause,
        '1-2': KeyFunction.previousTrack,
        '2-2': KeyFunction.nextTrack,
        '1-3': KeyFunction.voiceAssistant,
        '2-3': KeyFunction.ancCycle,
        '1-4': KeyFunction.ancCycle,
        '2-4': KeyFunction.ancCycle,
      };

  static Map<int, LedEffect> _defaultLedMap() => {
        LedScene.notPaired.code: LedEffect.redBlueFast,
        LedScene.disconnected.code: LedEffect.blueBreathing,
        LedScene.connected.code: LedEffect.allOff,
        LedScene.musicPlaying.code: LedEffect.allOff,
        LedScene.musicPaused.code: LedEffect.blueBreathing,
      };

  void applyPacket(RcspPacket packet) {
    if (packet.isCommand && packet.opcode == RcspOpcode.advDeviceNotify) {
      if (packet.payload.length >= 17) {
        _applyBatteryBytes(packet.payload.sublist(14, 17));
      }
      return;
    }

    if (!packet.isSuccess) return;

    switch (packet.opcode) {
      case RcspOpcode.advGetInfo:
        _applyAdvAttributes(packet.payload);
        break;
      case RcspOpcode.advDeviceNotify:
        if (packet.payload.length >= 17) {
          _applyBatteryBytes(packet.payload.sublist(14, 17));
        }
        break;
      case RcspOpcode.getSysInfo:
      case RcspOpcode.sysInfoAutoUpdate:
        if (packet.payload.isNotEmpty && packet.payload[0] == 0xFF) {
          _applySysAttributes(packet.payload.sublist(1));
        }
        break;
      case RcspOpcode.custom:
        // Handle vendor 0xF0 echoes if needed
        if (packet.payload.length >= 6 &&
            packet.payload[0] == 0xAA &&
            packet.payload[1] == 0xF0) {
          final cmd = packet.payload[2];
          final val = packet.payload[3];
          if (cmd == 0xD7 && val <= 2) {
            ancMode = AncMode.fromCode(val);
          } else if (cmd == 0xD4 && (val == 2 || val == 3)) {
            inEarDetection = val == 2;
          } else if (cmd == 0xA5) {
            spatialAudio = val != 0;
          }
        }
        break;
    }
  }

  void _applyAdvAttributes(List<int> data) {
    for (final entry in JieliRcspCodec.parseLtvList(data)) {
      final v = entry.value;
      switch (entry.type) {
        case AdvAttr.battery:
          _applyBatteryBytes(v);
          break;
        case AdvAttr.deviceName:
          final cleaned = v.takeWhile((b) => b != 0).toList();
          if (cleaned.isNotEmpty) {
            name = utf8.decode(cleaned, allowMalformed: true);
          }
          break;
        case AdvAttr.keySettings:
          // Triples of [keyNum, action, function]
          for (var i = 0; i + 2 < v.length; i += 3) {
            final ear = v[i];
            final act = v[i + 1];
            final fn = v[i + 2];
            keyMappings['$ear-$act'] = KeyFunction.fromCode(fn);
          }
          break;
        case AdvAttr.ledSettings:
          // Pairs of [scene, effect]
          for (var i = 0; i + 1 < v.length; i += 2) {
            ledMappings[v[i]] = LedEffect.fromCode(v[i + 1]);
          }
          break;
        case AdvAttr.micChannel:
          if (v.isNotEmpty) micChannel = v[0];
          break;
        case AdvAttr.workMode:
          if (v.isNotEmpty) {
            workModeRaw = v[0];
            gameMode = v[0] == 1;
          }
          break;
        case AdvAttr.productMsg:
          if (v.length >= 6) {
            final bd = ByteData.sublistView(v);
            vid = bd.getUint16(0, Endian.big);
            uid = bd.getUint16(2, Endian.big);
            pid = bd.getUint16(4, Endian.big);
          }
          break;
        case AdvAttr.inEarDetect:
          if (v.isNotEmpty) {
            inEarDetection = v[0] == 2 || v[0] == 1;
          }
          break;
        case AdvAttr.language:
          if (v.isNotEmpty) {
            language = utf8.decode(v, allowMalformed: true);
          }
          break;
        case AdvAttr.ancModeList:
          if (v.length >= 4) {
            final mask = ByteData.sublistView(v).getUint32(0, Endian.big);
            final modes = <int>{};
            for (var i = 0; i < 32; i++) {
              if ((mask & (1 << i)) != 0) modes.add(i);
            }
            if (modes.isNotEmpty) supportedAncModes = modes;
          }
          break;
      }
    }
  }

  void _applySysAttributes(List<int> data) {
    for (final entry in JieliRcspCodec.parseLtvList(data)) {
      final v = entry.value;
      switch (entry.type) {
        case SysAttr.currentVoiceMode:
          final detail = VoiceModeDetail.fromBytes(v);
          if (detail != null) {
            ancMode = AncMode.fromCode(detail.mode);
            voiceDetails[detail.mode] = detail;
          }
          break;
        case SysAttr.allVoiceModes:
          if (v.isNotEmpty) {
            final count = v[0];
            for (var i = 0; i < count; i++) {
              final offset = 1 + i * 9;
              if (offset + 9 <= v.length) {
                final detail = VoiceModeDetail.fromBytes(
                    v.sublist(offset, offset + 9));
                if (detail != null) {
                  voiceDetails[detail.mode] = detail;
                }
              }
            }
          }
          break;
        case SysAttr.eqValue:
          if (v.isNotEmpty) {
            final isDyn = (v[0] & 0x80) != 0;
            eqPresetIndex = v[0] & 0x7F;
            dynamicEq = isDyn;
            if (isDyn && v.length >= 2) {
              final bands = v[1].clamp(1, 32);
              if (v.length >= 2 + bands) {
                eqGains = v
                    .sublist(2, 2 + bands)
                    .map((b) => b > 127 ? b - 256 : b)
                    .toList();
              }
            } else if (!isDyn && v.length >= 11) {
              eqGains = v
                  .sublist(1, 11)
                  .map((b) => b > 127 ? b - 256 : b)
                  .toList();
            }
          }
          break;
        case SysAttr.eqPreset:
          if (v.isNotEmpty) {
            eqPresetIndex = v[0] & 0x7F;
          }
          break;
      }
    }
  }

  void _applyBatteryBytes(List<int> data) {
    BatterySlot? parseSlot(int raw) {
      final level = raw & 0x7F;
      if (level > 100) return null;
      return BatterySlot(level: level, isCharging: (raw & 0x80) != 0);
    }

    if (data.isNotEmpty) leftBattery = parseSlot(data[0]);
    if (data.length > 1) rightBattery = parseSlot(data[1]);
    if (data.length > 2) caseBattery = parseSlot(data[2]);
  }
}
