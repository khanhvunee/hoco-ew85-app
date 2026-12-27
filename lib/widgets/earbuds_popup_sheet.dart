import 'package:flutter/material.dart';

import '../protocol/jieli_rcsp.dart';
import '../services/ew85_controller.dart';
import 'battery_visual_card.dart';

/// AirPods-style Connection Pop-up overlay for Hoco EW85.
class EarbudsPopupSheet extends StatelessWidget {
  final Ew85Controller controller;

  const EarbudsPopupSheet({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final candidate = controller.popupCandidate;
    final state = controller.state;
    final isConnected = controller.phase == ConnectionPhase.connected ||
        controller.demoMode;
    final displayName = candidate?.name ?? state.name;

    final leftBat = candidate?.adv?.leftBattery ??
        state.leftBattery ??
        const BatterySlot(level: 90, isCharging: false);
    final rightBat = candidate?.adv?.rightBattery ??
        state.rightBattery ??
        const BatterySlot(level: 88, isCharging: false);
    final caseBat = candidate?.adv?.caseBattery ??
        state.caseBattery ??
        const BatterySlot(level: 75, isCharging: false);

    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutBack,
              builder: (context, value, child) {
                return Transform.translate(
                  offset: Offset(0, (1 - value) * 80),
                  child: Opacity(
                    opacity: value.clamp(0.0, 1.0),
                    child: child,
                  ),
                );
              },
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A2236), Color(0xFF101624)],
                  ),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: const Color(0xFF00D2FF).withOpacity(0.28),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00D2FF).withOpacity(0.18),
                      blurRadius: 32,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00D2FF).withOpacity(0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.bluetooth_audio,
                                  size: 14, color: Color(0xFF00D2FF)),
                              SizedBox(width: 5),
                              Text(
                                'POP-UP KẾT NỐI',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: Color(0xFF00D2FF),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: controller.dismissPopup,
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white60),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isConnected
                          ? 'Đã kết nối • JL AC7003 BT 5.4'
                          : 'Phát hiện tai nghe gần bạn (${candidate?.rssi ?? -48} dBm)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 112,
                      child: CustomPaint(
                        size: const Size(240, 112),
                        painter: Ew85IllustrationPainter(
                          isConnected: isConnected,
                          caseCharging: caseBat.isCharging,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _PopupBatteryPill(label: 'Tai Trái (L)', slot: leftBat),
                        _PopupBatteryPill(label: 'Hộp sạc', slot: caseBat),
                        _PopupBatteryPill(label: 'Tai Phải (R)', slot: rightBat),
                      ],
                    ),
                    if (isConnected) ...[
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: AncMode.values.map((m) {
                            final active = state.ancMode == m;
                            return Expanded(
                              child: GestureDetector(
                                onTap: () => controller.setAncMode(m),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? const Color(0xFF00D2FF)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    m == AncMode.anc
                                        ? 'Chống ồn'
                                        : m == AncMode.transparency
                                            ? 'Xuyên âm'
                                            : 'Tắt',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: active
                                          ? const Color(0xFF0B0F19)
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF00D2FF),
                          foregroundColor: const Color(0xFF0B0F19),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () async {
                          if (!isConnected && candidate != null) {
                            controller.dismissPopup();
                            await controller.connectToDevice(
                              candidate.device,
                              displayName: candidate.name,
                            );
                          } else {
                            controller.dismissPopup();
                          }
                        },
                        child: Text(
                          isConnected
                              ? 'Vào bảng điều khiển'
                              : 'Kết nối với Hoco EW85',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PopupBatteryPill extends StatelessWidget {
  final String label;
  final BatterySlot slot;

  const _PopupBatteryPill({required this.label, required this.slot});

  @override
  Widget build(BuildContext context) {
    final color = slot.level > 50
        ? const Color(0xFF10B981)
        : slot.level > 20
            ? const Color(0xFFF59E0B)
            : const Color(0xFFEF4444);

    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: CircularProgressIndicator(
                value: slot.level / 100,
                strokeWidth: 4.5,
                backgroundColor: Colors.white12,
                color: color,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (slot.isCharging)
                  const Icon(Icons.bolt_rounded,
                      size: 13, color: Color(0xFFFBBF24)),
                Text(
                  '${slot.level}%',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Colors.white70),
        ),
      ],
    );
  }
}
