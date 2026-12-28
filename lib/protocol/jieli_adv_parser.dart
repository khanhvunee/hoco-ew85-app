import 'dart:typed_data';

import 'jieli_rcsp.dart';

/// Parsed JieLi TWS (`0x05D6`) or Apple Proximity Pairing (`0x004C` type `0x07`)
/// BLE advertising payload used for instant Connection Pop-ups.
class JieliAdvPacket {
  final int companyId;
  final int uid;
  final int pid;
  final int deviceType;
  final int version;
  final int status;
  final BatterySlot? leftBattery;
  final BatterySlot? rightBattery;
  final BatterySlot? caseBattery;
  final int seq;
  final String? edrMac;
  final bool needAuth;

  const JieliAdvPacket({
    required this.companyId,
    required this.uid,
    required this.pid,
    required this.deviceType,
    required this.version,
    required this.status,
    this.leftBattery,
    this.rightBattery,
    this.caseBattery,
    this.seq = 0,
    this.edrMac,
    this.needAuth = true,
  });

  bool get isAppleProximitySpoof => companyId == 0x004C;

  /// Returns true if the earbud name, service UUIDs, or manufacturer data
  /// match Hoco EW85, JieLi TWS, or AirPods-protocol TWS pop-ups.
  static bool isPotentialEw85({
    required String advName,
    required Map<int, List<int>> manufacturerData,
    required List<String> serviceUuids,
  }) {
    final lower = advName.toLowerCase();
    if (lower.contains('ew85') ||
        lower.contains('hoco') ||
        lower.contains('jl_tws') ||
        lower.contains('ac7003')) {
      return true;
    }
    for (final uuid in serviceUuids) {
      final u = uuid.toLowerCase();
      if (u.contains('ae00') || u.contains('ae30')) return true;
    }
    for (final entry in manufacturerData.entries) {
      if (parse(entry.key, entry.value) != null) return true;
    }
    return false;
  }

  /// Parses JieLi TWS (`0x05D6` / `0x574C`) OR Apple Proximity Pairing (`0x004C` type `0x07`)
  /// BLE manufacturer-specific advertising bytes.
  static JieliAdvPacket? parse(int companyId, List<int> data) {
    if (companyId == 0x004C) {
      return _parseAppleProximity(data);
    }

    if (data.length < 15) return null;
    final bytes = Uint8List.fromList(data);
    final bd = ByteData.sublistView(bytes);

    final uid = bd.getUint16(0, Endian.little);
    final pid = bd.getUint16(2, Endian.little);
    final typeVer = bytes[4];
    final deviceType = (typeVer >> 4) & 0x0F;
    final version = typeVer & 0x0F;

    final isJieliCompany = companyId == 0x05D6 || companyId == 0x574C;
    if (!isJieliCompany && deviceType != 2) {
      return null;
    }

    final edrParts = bytes
        .sublist(5, 11)
        .reversed
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .toList();
    final edrMac = edrParts.join(':');

    final status = bytes[11];
    final left = _parseBattery(bytes[12]);
    final right = _parseBattery(bytes[13]);
    final box = _parseBattery(bytes[14]);
    final seq = bytes.length > 15 ? bytes[15] : 0;

    if (!isJieliCompany && (left == null && right == null)) {
      return null;
    }

    return JieliAdvPacket(
      companyId: companyId,
      uid: uid,
      pid: pid,
      deviceType: deviceType,
      version: version,
      status: status,
      leftBattery: left,
      rightBattery: right,
      caseBattery: box,
      seq: seq,
      edrMac: edrMac,
    );
  }

  /// Parses Apple Continuity Proximity Pairing (`0x004C` -> `0x07 0x19 ...`)
  /// commonly used by Hoco / JieLi earbuds for iOS Pop-up animations.
  static JieliAdvPacket? _parseAppleProximity(List<int> data) {
    if (data.length < 9 || data[0] != 0x07 || data[1] < 0x13) {
      return null;
    }
    final pid = data[3] | (data[4] << 8);
    final statusByte = data[5];
    final podsBat = data[6];
    final caseAndCharge = data[7];

    // Nibbles 0..10 represent 0%..100%; 15 (0xF) means disconnected/unknown.
    final rawL = (podsBat >> 4) & 0x0F;
    final rawR = podsBat & 0x0F;
    final rawC = caseAndCharge & 0x0F;
    final chgFlags = (caseAndCharge >> 4) & 0x07;

    BatterySlot? toSlot(int nibble, bool charging) {
      if (nibble > 10) return null;
      return BatterySlot(level: (nibble * 10).clamp(0, 100), isCharging: charging);
    }

    return JieliAdvPacket(
      companyId: 0x004C,
      uid: 0x004C,
      pid: pid,
      deviceType: 2,
      version: 1,
      status: statusByte == 0 ? 1 : statusByte,
      leftBattery: toSlot(rawL, (chgFlags & 0x01) != 0),
      rightBattery: toSlot(rawR, (chgFlags & 0x02) != 0),
      caseBattery: toSlot(rawC, (chgFlags & 0x04) != 0),
      seq: data.length > 8 ? data[8] : 0,
    );
  }

  static BatterySlot? _parseBattery(int raw) {
    final level = raw & 0x7F;
    if (level > 100) return null;
    return BatterySlot(level: level, isCharging: (raw & 0x80) != 0);
  }
}
