import 'dart:typed_data';

import 'jieli_rcsp.dart';

/// Parsed JieLi TWS BLE advertising payload (`JLTwsAdv`) used for
/// instant AirPods-style Connection Pop-up when opening the EW85 case.
class JieliAdvPacket {
  final int companyId;
  final int uid;
  final int pid;
  final int deviceType;
  final int version;
  final int status; // 0: hide, 1: unbonded/pairable, 2: connected, 3: reconnecting, 4: pairing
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

  /// Returns true if the earbud name or manufacturer data matches Hoco EW85 / JieLi TWS.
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
      if (uuid.toLowerCase().contains('ae00')) return true;
    }
    for (final entry in manufacturerData.entries) {
      if (parse(entry.key, entry.value) != null) return true;
    }
    return false;
  }

  /// Parses JieLi TWS manufacturer-specific BLE advertising bytes.
  ///
  /// Standard JieLi company ID is `0x05D6` (or custom vendor IDs using the
  /// JieLi ADV layout: `[UID(2)] [PID(2)] [Type|Ver(1)] [EDR(6)] [Status(1)] [L(1)] [R(1)] [Box(1)] [Seq(1)] ...`).
  static JieliAdvPacket? parse(int companyId, List<int> data) {
    // Check known JieLi company ID or valid JieLi TWS packet length >= 16 bytes
    // with deviceType == 2 (TWS) or 3 (Headset)
    if (data.length < 15) return null;
    final bytes = Uint8List.fromList(data);
    final bd = ByteData.sublistView(bytes);

    final uid = bd.getUint16(0, Endian.little);
    final pid = bd.getUint16(2, Endian.little);
    final typeVer = bytes[4];
    final deviceType = (typeVer >> 4) & 0x0F;
    final version = typeVer & 0x0F;

    // Validate typical JieLi TWS packet signatures:
    // Company ID 0x05D6 (Zhuhai JieLi) OR deviceType == 2 (TWS) with valid battery <= 100
    final isJieliCompany = companyId == 0x05D6 || companyId == 0x574C;
    if (!isJieliCompany && deviceType != 2) {
      return null;
    }

    // EDR MAC: bytes 5..10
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

  static BatterySlot? _parseBattery(int raw) {
    final level = raw & 0x7F;
    if (level > 100) return null;
    return BatterySlot(level: level, isCharging: (raw & 0x80) != 0);
  }
}
