import 'package:flutter/material.dart';

import '../protocol/jieli_rcsp.dart';
import '../services/ew85_controller.dart';
import 'battery_visual_card.dart';

/// Clean minimalist white AirPods-style Connection Pop-up.
class EarbudsPopupSheet extends StatelessWidget {
  final Ew85Controller controller;

  const EarbudsPopupSheet({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final candidate = controller.popupCandidate;
    final state = controller.state;
    final isConnected =
        controller.phase == ConnectionPhase.connected || controller.demoMode;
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
      color: Colors.black38,
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                return Transform.translate(
                  offset: Offset(0, (1 - value) * 70),
                  child: Opacity(
                    opacity: value.clamp(0.0, 1.0),
                    child: child,
                  ),
                );
              },
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 36,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'AETHER',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: controller.dismissPopup,
                          icon: const Icon(Icons.close_rounded,
                              color: Color(0xFF6B7280)),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isConnected
                          ? 'Đã kết nối sẵn sàng'
                          : 'Phát hiện thiết bị gần bạn (${candidate?.rssi ?? -48} dBm)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF6B7280),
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
                        _PopupBatteryPill(label: 'Tai Trái', slot: leftBat),
                        _PopupBatteryPill(label: 'Hộp sạc', slot: caseBat),
                        _PopupBatteryPill(label: 'Tai Phải', slot: rightBat),
                      ],
                    ),
                    if (isConnected) ...[
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(14),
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
                                        ? Colors.white
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: active
                                        ? const [
                                            BoxShadow(
                                              color: Color(0x12000000),
                                              blurRadius: 6,
                                              offset: Offset(0, 2),
                                            ),
                                          ]
                                        : null,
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
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: active
                                          ? const Color(0xFF111827)
                                          : const Color(0xFF6B7280),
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
                          backgroundColor: const Color(0xFF111827),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () async {
                          if (!isConnected && candidate != null) {
                            controller.dismissPopup();
                            await controller.pairAndConnect(
                              candidate.device,
                              displayName: candidate.name,
                            );
                          } else {
                            controller.dismissPopup();
                          }
                        },
                        child: Text(
                          isConnected ? 'Xong' : 'Kết nối',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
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
    final color = slot.level <= 20
        ? const Color(0xFFDC2626)
        : const Color(0xFF111827);

    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 52,
              height: 52,
              child: CircularProgressIndicator(
                value: slot.level / 100,
                strokeWidth: 3.5,
                backgroundColor: const Color(0xFFE5E7EB),
                color: color,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (slot.isCharging)
                  const Icon(Icons.bolt_rounded,
                      size: 13, color: Color(0xFF16A34A)),
                Text(
                  '${slot.level}%',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: Color(0xFF6B7280),
          ),
        ),
      ],
    );
  }
}
