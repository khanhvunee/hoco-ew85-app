import 'dart:io';

import 'package:flutter/material.dart';

import '../protocol/jieli_adv_parser.dart';
import '../services/ew85_controller.dart';

class BleScanSheet extends StatefulWidget {
  final Ew85Controller controller;

  const BleScanSheet({super.key, required this.controller});

  @override
  State<BleScanSheet> createState() => _BleScanSheetState();
}

class _BleScanSheetState extends State<BleScanSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.startScan();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final items = widget.controller.discoveredDevices.values.toList()
          ..sort((a, b) {
            if (a.isActiveAudio != b.isActiveAudio) {
              return a.isActiveAudio ? -1 : 1;
            }
            final aHoco = _isPreferred(a) ? 1 : 0;
            final bHoco = _isPreferred(b) ? 1 : 0;
            if (aHoco != bHoco) return bHoco.compareTo(aHoco);
            if (a.isSystemPaired != b.isSystemPaired) {
              return a.isSystemPaired ? -1 : 1;
            }
            return b.rssi.compareTo(a.rssi);
          });
        final scanning = widget.controller.phase == ConnectionPhase.scanning;
        final audioRoute = widget.controller.activeAudioRouteName;

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.bluetooth_rounded,
                        color: Color(0xFF111827)),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Ghép đôi thiết bị',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827),
                        ),
                      ),
                    ),
                    if (scanning)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF111827),
                        ),
                      )
                    else
                      TextButton(
                        onPressed: () => widget.controller.startScan(),
                        child: const Text(
                          'Quét lại',
                          style: TextStyle(
                            color: Color(0xFF111827),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Text(
                    audioRoute != null && audioRoute.isNotEmpty
                        ? 'Đang phát âm thanh qua "$audioRoute". Nếu chưa thấy ở dưới, mở nắp hộp sạc hoặc ngắt kết nối Bluetooth tạm thời rồi quét lại.'
                        : 'Chọn tai nghe một lần để lưu thiết bị. Những lần sau khi mở app Aether sẽ tự động kết nối.',
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xFF4B5563)),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Hiện tất cả thiết bị BLE (kể cả không tên)',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
                  ),
                  value: widget.controller.showAllBleDevices,
                  activeColor: const Color(0xFF111827),
                  onChanged: widget.controller.setShowAllBleDevices,
                ),
                if (widget.controller.statusError != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      widget.controller.statusError!,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFB91C1C)),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 330),
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            children: [
                              const Icon(Icons.earbuds_outlined,
                                  size: 42, color: Color(0xFFD1D5DB)),
                              const SizedBox(height: 10),
                              Text(
                                scanning
                                    ? 'Đang tìm tai nghe đã ghép đôi & BLE...'
                                    : 'Chưa tìm thấy thiết bị. Hãy mở nắp hộp sạc hoặc bật "Hiện tất cả BLE" rồi bấm Quét lại.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final d = items[index];
                            final preferred = _isPreferred(d);
                            return ListTile(
                              tileColor: const Color(0xFFF9FAFB),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: preferred || d.isSystemPaired
                                      ? const Color(0xFF111827)
                                      : const Color(0xFFE5E7EB),
                                ),
                              ),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFFF3F4F6),
                                child: Icon(
                                  Icons.earbuds_rounded,
                                  color: preferred || d.isSystemPaired
                                      ? const Color(0xFF111827)
                                      : const Color(0xFF6B7280),
                                ),
                              ),
                              title: Text(
                                d.name,
                                style: const TextStyle(
                                  color: Color(0xFF111827),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                _subtitleFor(d),
                                style: const TextStyle(
                                    fontSize: 11.5, color: Color(0xFF6B7280)),
                              ),
                              trailing: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF111827),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14),
                                ),
                                onPressed: () async {
                                  Navigator.pop(context);
                                  await widget.controller.pairAndConnect(
                                    d.id,
                                    displayName: d.name,
                                  );
                                },
                                child: Text(
                                  Platform.isAndroid && !d.isSystemPaired
                                      ? 'Pair'
                                      : 'Kết nối',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _isPreferred(DiscoveredEw85 d) {
    if (d.adv != null || d.mfgCompanyId == 0x05D6) return true;
    return JieliAdvPacket.isPotentialEw85(
      advName: d.name,
      manufacturerData: const {},
      serviceUuids: const [],
    );
  }

  String _subtitleFor(DiscoveredEw85 d) {
    final prefix = d.isActiveAudio
        ? 'Đang phát âm thanh • '
        : d.isSystemPaired
            ? 'Đã ghép đôi • '
            : '';
    final mfg = d.mfgCompanyId != 0
        ? '0x${d.mfgCompanyId.toRadixString(16).toUpperCase().padLeft(4, '0')} • '
        : '';
    final adv = d.adv;
    if (adv != null &&
        (adv.leftBattery != null || adv.rightBattery != null)) {
      return '${prefix}L ${adv.leftBattery?.level ?? '--'}% • R ${adv.rightBattery?.level ?? '--'}% • Hộp ${adv.caseBattery?.level ?? '--'}% (${d.rssi} dBm)';
    }
    return '$prefix$mfg${d.id} • ${d.rssi} dBm';
  }
}
