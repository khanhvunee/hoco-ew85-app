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
            final aHoco = _isHoco(a) ? 1 : 0;
            final bHoco = _isHoco(b) ? 1 : 0;
            if (aHoco != bHoco) return bHoco.compareTo(aHoco);
            if (a.isSystemPaired != b.isSystemPaired) {
              return a.isSystemPaired ? -1 : 1;
            }
            return b.rssi.compareTo(a.rssi);
          });
        final scanning = widget.controller.phase == ConnectionPhase.scanning;

        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF141B2D),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.bluetooth_searching_rounded,
                        color: Color(0xFF00D2FF)),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Tìm tai nghe Hoco EW85',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (scanning)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF00D2FF),
                        ),
                      )
                    else
                      TextButton(
                        onPressed: () => widget.controller.startScan(),
                        child: const Text('Quét lại'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D2FF).withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: const Color(0xFF00D2FF).withOpacity(0.24)),
                  ),
                  child: const Text(
                    'Mẹo: Hãy kết nối "Hoco EW85" trong Cài đặt Bluetooth của điện thoại trước, sau đó chọn thiết bị trong danh sách bên dưới.',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Hiện tất cả thiết bị BLE (kể cả không tên)',
                    style: TextStyle(fontSize: 12.5, color: Colors.white70),
                  ),
                  value: widget.controller.showAllBleDevices,
                  activeColor: const Color(0xFF00D2FF),
                  onChanged: widget.controller.setShowAllBleDevices,
                ),
                if (widget.controller.statusError != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.controller.statusError!,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFFFCA5A5)),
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
                              Icon(Icons.earbuds_outlined,
                                  size: 44,
                                  color: Colors.white.withOpacity(0.25)),
                              const SizedBox(height: 10),
                              Text(
                                scanning
                                    ? 'Đang quét thiết bị đã ghép đôi & BLE...'
                                    : 'Chưa thấy thiết bị nào. Thử bật "Hiện tất cả BLE" hoặc mở nắp hộp sạc rồi bấm Quét lại.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white54),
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
                            final isHoco = _isHoco(d);
                            return ListTile(
                              tileColor: Colors.white.withOpacity(0.05),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: isHoco
                                      ? const Color(0xFF00D2FF).withOpacity(0.45)
                                      : d.isSystemPaired
                                          ? const Color(0xFF10B981)
                                              .withOpacity(0.35)
                                          : Colors.white10,
                                ),
                              ),
                              leading: CircleAvatar(
                                backgroundColor: isHoco
                                    ? const Color(0xFF00D2FF).withOpacity(0.2)
                                    : d.isSystemPaired
                                        ? const Color(0xFF10B981)
                                            .withOpacity(0.18)
                                        : Colors.white10,
                                child: Icon(
                                  Icons.earbuds_rounded,
                                  color: isHoco
                                      ? const Color(0xFF00D2FF)
                                      : d.isSystemPaired
                                          ? const Color(0xFF10B981)
                                          : Colors.white70,
                                ),
                              ),
                              title: Text(
                                d.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                _subtitleFor(d),
                                style: const TextStyle(
                                    fontSize: 11.5, color: Colors.white60),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (Platform.isAndroid && !d.isSystemPaired)
                                    IconButton(
                                      tooltip: 'Pair hệ thống',
                                      icon: const Icon(Icons.link_rounded,
                                          color: Colors.white70, size: 20),
                                      onPressed: () => widget.controller
                                          .pairAndConnectAndroid(d.device),
                                    ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF00D2FF),
                                      foregroundColor: const Color(0xFF0B0F19),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                    ),
                                    onPressed: () async {
                                      Navigator.pop(context);
                                      await widget.controller.connectToDevice(
                                        d.device,
                                        displayName: d.name,
                                      );
                                    },
                                    child: const Text('Kết nối'),
                                  ),
                                ],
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

  bool _isHoco(DiscoveredEw85 d) {
    return JieliAdvPacket.isPotentialEw85(
      advName: d.name,
      manufacturerData: const {},
      serviceUuids: const [],
    );
  }

  String _subtitleFor(DiscoveredEw85 d) {
    final prefix = d.isSystemPaired ? 'Đã ghép đôi • ' : '';
    final adv = d.adv;
    if (adv != null &&
        (adv.leftBattery != null || adv.rightBattery != null)) {
      return '${prefix}L ${adv.leftBattery?.level ?? '--'}% • R ${adv.rightBattery?.level ?? '--'}% • Case ${adv.caseBattery?.level ?? '--'}% (${d.rssi} dBm)';
    }
    return '$prefix${d.device.remoteId.str} • ${d.rssi} dBm';
  }
}
