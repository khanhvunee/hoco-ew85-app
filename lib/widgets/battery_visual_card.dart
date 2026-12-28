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
    final statusText = connected
        ? 'Đã kết nối'
        : controller.isAutoConnecting ||
                controller.phase == ConnectionPhase.connecting ||
                controller.phase == ConnectionPhase.authenticating
            ? 'Đang tự động kết nối...'
            : controller.demoMode
                ? 'Xem trước Demo'
                : 'Chưa kết nối';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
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
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: connected
                                ? const Color(0xFF16A34A)
                                : controller.demoMode
                                    ? const Color(0xFF111827)
                                    : const Color(0xFF9CA3AF),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          statusText,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF6B7280),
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
                        letterSpacing: -0.4,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.pid != null
                          ? 'Bluetooth Audio • ID 0x${s.pid!.toRadixString(16).toUpperCase().padLeft(4, '0')}'
                          : (controller.activeAudioRouteName != null && !connected
                              ? 'Âm thanh đang phát: ${controller.activeAudioRouteName}'
                              : 'Bluetooth 5.4 Audio'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF111827),
                  side: const BorderSide(color: Color(0xFFE5E7EB)),
                  backgroundColor: const Color(0xFFF9FAFB),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onPressed: connected
                    ? controller.refreshDeviceState
                    : onScanPressed,
                icon: Icon(
                  connected ? Icons.refresh_rounded : Icons.bluetooth_rounded,
                  size: 17,
                ),
                label: Text(
                  connected ? 'Làm mới' : 'Ghép đôi',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 96,
            child: CustomPaint(
              size: const Size(220, 96),
              painter: Ew85IllustrationPainter(
                isConnected: ready,
                caseCharging: s.caseBattery?.isCharging ?? false,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _BatteryTile(
                  title: 'Tai Trái',
                  slot: s.leftBattery,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BatteryTile(
                  title: 'Hộp sạc',
                  slot: s.caseBattery,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BatteryTile(
                  title: 'Tai Phải',
                  slot: s.rightBattery,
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

  const _BatteryTile({
    required this.title,
    required this.slot,
  });

  @override
  Widget build(BuildContext context) {
    final pct = slot?.level;
    final charging = slot?.isCharging ?? false;
    final barColor = pct == null
        ? const Color(0xFFD1D5DB)
        : pct <= 20
            ? const Color(0xFFDC2626)
            : const Color(0xFF111827);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                pct != null ? '$pct%' : '--%',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: pct != null
                      ? const Color(0xFF111827)
                      : const Color(0xFF9CA3AF),
                ),
              ),
              if (charging) ...[
                const SizedBox(width: 3),
                const Icon(Icons.bolt_rounded,
                    size: 15, color: Color(0xFF16A34A)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct != null ? pct / 100 : 0,
              minHeight: 3.5,
              backgroundColor: const Color(0xFFE5E7EB),
              color: barColor,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimal pearl-white luxury illustration of TWS earbuds and charging case.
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

    // Soft ground shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 48), width: 150, height: 12),
      Paint()
        ..color = const Color(0x12000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Charging case (pearl white)
    final caseBody = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy + 4), width: 72, height: 76),
      const Radius.circular(22),
    );
    final casePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFFFF), Color(0xFFF1F3F5)],
      ).createShader(caseBody.outerRect);
    canvas.drawRRect(caseBody, casePaint);

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFD1D5DB);
    canvas.drawRRect(caseBody, borderPaint);

    // Case lid seam
    canvas.drawLine(
      Offset(cx - 35, cy - 14),
      Offset(cx + 35, cy - 14),
      Paint()
        ..color = const Color(0xFFE5E7EB)
        ..strokeWidth = 1.2,
    );

    // Minimal status LED dot
    canvas.drawCircle(
      Offset(cx, cy + 5),
      3,
      Paint()
        ..color = caseCharging
            ? const Color(0xFFF59E0B)
            : (isConnected ? const Color(0xFF16A34A) : const Color(0xFFD1D5DB)),
    );

    _drawBud(canvas, Offset(cx - 66, cy - 4), isLeft: true);
    _drawBud(canvas, Offset(cx + 66, cy - 4), isLeft: false);
  }

  void _drawBud(Canvas canvas, Offset pos, {required bool isLeft}) {
    final dir = isLeft ? 1.0 : -1.0;
    final budPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), Color(0xFFE5E7EB)],
      ).createShader(Rect.fromCenter(center: pos, width: 32, height: 64));

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFFD1D5DB);

    final stem = RRect.fromRectAndRadius(
      Rect.fromLTWH(pos.dx - 4.5, pos.dy, 9, 44),
      const Radius.circular(4.5),
    );
    canvas.drawRRect(stem, budPaint);
    canvas.drawRRect(stem, strokePaint);

    final headCenter = Offset(pos.dx + dir * 7, pos.dy - 4);
    final headRect = Rect.fromCenter(center: headCenter, width: 24, height: 22);
    canvas.drawOval(headRect, budPaint);
    canvas.drawOval(headRect, strokePaint);

    // Acoustic mesh
    canvas.drawCircle(
      Offset(headCenter.dx + dir * 5, headCenter.dy),
      3.8,
      Paint()..color = const Color(0xFF374151),
    );
  }

  @override
  bool shouldRepaint(covariant Ew85IllustrationPainter oldDelegate) {
    return oldDelegate.isConnected != isConnected ||
        oldDelegate.caseCharging != caseCharging;
  }
}
