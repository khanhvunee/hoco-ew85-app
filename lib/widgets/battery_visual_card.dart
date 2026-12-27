import 'package:flutter/material.dart';

import '../protocol/jieli_rcsp.dart';
import '../services/ew85_controller.dart';

class BatteryVisualCard extends StatelessWidget {
  final Ew85Controller controller;
  final VoidCallback onScanPressed;

  const BatteryVisualCard({
    super.key,
    required this.controller,
    required this.onScanPressed,
  });

  @override
  Widget build(BuildContext context) {
    final s = controller.state;
    final connected = controller.phase == ConnectionPhase.connected;
    final ready = controller.isReady;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF172036), Color(0xFF0E1422)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: ready
              ? const Color(0xFF00D2FF).withOpacity(0.32)
              : Colors.white10,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: connected
                                ? const Color(0xFF10B981)
                                : controller.demoMode
                                    ? const Color(0xFFF59E0B)
                                    : Colors.white38,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          connected
                              ? 'Đã kết nối BLE'
                              : controller.demoMode
                                  ? 'Chế độ Demo'
                                  : 'Chưa kết nối',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: connected
                                ? const Color(0xFF10B981)
                                : controller.demoMode
                                    ? const Color(0xFFF59E0B)
                                    : Colors.white60,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.name,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.pid != null
                          ? 'JL AC7003 • PID 0x${s.pid!.toRadixString(16).toUpperCase().padLeft(4, '0')}'
                          : 'Chipset JL AC7003 • Bluetooth 5.4',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF00D2FF).withOpacity(0.16),
                  foregroundColor: const Color(0xFF00D2FF),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onPressed: connected
                    ? controller.refreshDeviceState
                    : onScanPressed,
                icon: Icon(
                  connected ? Icons.refresh_rounded : Icons.bluetooth_searching,
                  size: 18,
                ),
                label: Text(connected ? 'Làm mới' : 'Kết nối'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 112,
            child: CustomPaint(
              size: const Size(240, 112),
              painter: Ew85IllustrationPainter(
                isConnected: ready,
                caseCharging: s.caseBattery?.isCharging ?? false,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _BatteryTile(
                  title: 'Tai Trái (L)',
                  slot: s.leftBattery,
                  icon: Icons.earbuds_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BatteryTile(
                  title: 'Hộp sạc',
                  slot: s.caseBattery,
                  icon: Icons.battery_charging_full_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BatteryTile(
                  title: 'Tai Phải (R)',
                  slot: s.rightBattery,
                  icon: Icons.earbuds_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BatteryTile extends StatelessWidget {
  final String title;
  final BatterySlot? slot;
  final IconData icon;

  const _BatteryTile({
    required this.title,
    required this.slot,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final pct = slot?.level;
    final charging = slot?.isCharging ?? false;
    final color = pct == null
        ? Colors.white30
        : pct > 50
            ? const Color(0xFF10B981)
            : pct > 20
                ? const Color(0xFFF59E0B)
                : const Color(0xFFEF4444);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: Colors.white60),
              if (charging) ...[
                const SizedBox(width: 3),
                const Icon(Icons.bolt_rounded,
                    size: 14, color: Color(0xFFFBBF24)),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pct != null ? '$pct%' : '--%',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: pct != null ? Colors.white : Colors.white38,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct != null ? pct / 100 : 0,
              minHeight: 4,
              backgroundColor: Colors.white12,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
        ],
      ),
    );
  }
}

/// Custom vector illustration of the Hoco EW85 semi-in-ear earbuds + charging case.
class Ew85IllustrationPainter extends CustomPainter {
  final bool isConnected;
  final bool caseCharging;

  const Ew85IllustrationPainter({
    required this.isConnected,
    this.caseCharging = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Subtle ambient glow
    final glowPaint = Paint()
      ..color = (isConnected ? const Color(0xFF00D2FF) : Colors.white)
          .withOpacity(isConnected ? 0.14 : 0.05)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26);
    canvas.drawCircle(Offset(cx, cy), 52, glowPaint);

    // Charging case (center)
    final caseBody = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 6), width: 72, height: 76),
      const Radius.circular(22),
    );
    final casePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2D3954), Color(0xFF192133)],
      ).createShader(caseBody.outerRect);
    canvas.drawRRect(caseBody, casePaint);

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white.withOpacity(0.22);
    canvas.drawRRect(caseBody, borderPaint);

    // Case lid seam
    canvas.drawLine(
      Offset(cx - 35, cy - 12),
      Offset(cx + 35, cy - 12),
      Paint()
        ..color = Colors.black38
        ..strokeWidth = 1.5,
    );

    // Case status LED
    canvas.drawCircle(
      Offset(cx, cy + 6),
      3.5,
      Paint()
        ..color = caseCharging
            ? const Color(0xFFF59E0B)
            : (isConnected ? const Color(0xFF10B981) : const Color(0xFF00D2FF)),
    );

    // Left earbud
    _drawBud(canvas, Offset(cx - 66, cy - 4), isLeft: true);
    // Right earbud
    _drawBud(canvas, Offset(cx + 66, cy - 4), isLeft: false);
  }

  void _drawBud(Canvas canvas, Offset pos, {required bool isLeft}) {
    final dir = isLeft ? 1.0 : -1.0;
    final budPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE2E8F0), Color(0xFF94A3B8)],
      ).createShader(Rect.fromCenter(center: pos, width: 32, height: 64));

    // Stem
    final stem = RRect.fromRectAndRadius(
      Rect.fromLTWH(pos.dx - 4.5, pos.dy, 9, 44),
      const Radius.circular(4.5),
    );
    canvas.drawRRect(stem, budPaint);

    // Earbud head (semi-in-ear)
    final headCenter = Offset(pos.dx + dir * 7, pos.dy - 4);
    canvas.drawOval(
      Rect.fromCenter(center: headCenter, width: 24, height: 22),
      budPaint,
    );

    // Acoustic mesh accent
    canvas.drawCircle(
      Offset(headCenter.dx + dir * 5, headCenter.dy),
      4,
      Paint()..color = const Color(0xFF1E293B),
    );

    // Touch sensor indicator ring
    canvas.drawCircle(
      Offset(pos.dx, pos.dy + 10),
      2.2,
      Paint()
        ..color = isConnected
            ? const Color(0xFF00D2FF)
            : Colors.black26,
    );
  }

  @override
  bool shouldRepaint(covariant Ew85IllustrationPainter oldDelegate) {
    return oldDelegate.isConnected != isConnected ||
        oldDelegate.caseCharging != caseCharging;
  }
}
