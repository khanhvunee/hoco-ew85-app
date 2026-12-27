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
          ..sort((a, b) => b.rssi.compareTo(a.rssi));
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
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Mở nắp hộp sạc Hoco EW85 hoặc kết nối Bluetooth trước rồi chọn thiết bị bên dưới.',
                    style: TextStyle(fontSize: 12.5, color: Colors.white60),
                  ),
                ),
                if (widget.controller.statusError != null) ...[
                  const SizedBox(height: 10),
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
                          fontSize: 12.5, color: Color(0xFFFCA5A5)),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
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
                                    ? 'Đang quét các thiết bị BLE xung quanh...'
                                    : 'Chưa thấy thiết bị nào. Hãy thử bật Demo hoặc quét lại.',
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
                            final isHoco = JieliAdvPacket.isPotentialEw85(
                              advName: d.name,
                              manufacturerData: const {},
                              serviceUuids: const [],
                            );
                            return ListTile(
                              tileColor: Colors.white.withOpacity(0.05),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: isHoco
                                      ? const Color(0xFF00D2FF).withOpacity(0.4)
                                      : Colors.white10,
                                ),
                              ),
                              leading: CircleAvatar(
                                backgroundColor: isHoco
                                    ? const Color(0xFF00D2FF).withOpacity(0.2)
                                    : Colors.white10,
                                child: Icon(
                                  Icons.earbuds_rounded,
                                  color: isHoco
                                      ? const Color(0xFF00D2FF)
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
                                    fontSize: 12, color: Colors.white60),
                              ),
                              trailing: FilledButton(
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

  String _subtitleFor(DiscoveredEw85 d) {
    final adv = d.adv;
    if (adv != null &&
        (adv.leftBattery != null || adv.rightBattery != null)) {
      return 'L ${adv.leftBattery?.level ?? '--'}% • R ${adv.rightBattery?.level ?? '--'}% • Case ${adv.caseBattery?.level ?? '--'}% (${d.rssi} dBm)';
    }
    return '${d.device.remoteId.str} • ${d.rssi} dBm';
  }
}
