import 'package:flutter/material.dart';

import '../protocol/jieli_rcsp.dart';
import '../services/ew85_controller.dart';
import '../widgets/battery_visual_card.dart';
import '../widgets/eq_curve_painter.dart';
import 'scan_sheet.dart';

class HomeScreen extends StatefulWidget {
  final Ew85Controller controller;

  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;
  int _selectedEar = 1; // 1 = Left, 2 = Right
  LedScene _selectedLedScene = LedScene.connected;
  final TextEditingController _rawHexCtrl = TextEditingController();

  @override
  void dispose() {
    _rawHexCtrl.dispose();
    super.dispose();
  }

  void _openScanSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BleScanSheet(controller: widget.controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;

        return Scaffold(
          backgroundColor: const Color(0xFF0B0F19),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0B0F19),
            elevation: 0,
            title: Row(
              children: [
                const Text(
                  'Hoco EW85',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D2FF).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'AC7003',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF00D2FF),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Xem Pop-up Kết nối',
                onPressed: ctrl.triggerPopupPreview,
                icon: const Icon(Icons.bolt_rounded, color: Color(0xFF00D2FF)),
              ),
              if (ctrl.phase == ConnectionPhase.connected)
                IconButton(
                  tooltip: 'Ngắt kết nối',
                  onPressed: () => ctrl.disconnect(),
                  icon: const Icon(Icons.link_off_rounded,
                      color: Color(0xFFEF4444)),
                )
              else
                IconButton(
                  tooltip: 'Quét BLE',
                  onPressed: _openScanSheet,
                  icon: const Icon(Icons.bluetooth_searching_rounded),
                ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              _buildControlsTab(ctrl),
              _buildEqTab(ctrl),
              _buildTouchTab(ctrl),
              _buildDeviceTab(ctrl),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            backgroundColor: const Color(0xFF111827),
            indicatorColor: const Color(0xFF00D2FF).withOpacity(0.18),
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.tune_rounded),
                selectedIcon:
                    Icon(Icons.tune_rounded, color: Color(0xFF00D2FF)),
                label: 'Điều khiển',
              ),
              NavigationDestination(
                icon: Icon(Icons.equalizer_rounded),
                selectedIcon:
                    Icon(Icons.equalizer_rounded, color: Color(0xFF00D2FF)),
                label: 'Equalizer',
              ),
              NavigationDestination(
                icon: Icon(Icons.touch_app_rounded),
                selectedIcon:
                    Icon(Icons.touch_app_rounded, color: Color(0xFF00D2FF)),
                label: 'Cảm ứng',
              ),
              NavigationDestination(
                icon: Icon(Icons.earbuds_rounded),
                selectedIcon:
                    Icon(Icons.earbuds_rounded, color: Color(0xFF00D2FF)),
                label: 'Thiết bị',
              ),
            ],
          ),
        );
      },
    );
  }

  // =========================================================================
  // TAB 1: CONTROLS (Battery, ANC, Gains, Game Mode, Spatial, In-Ear, Mic)
  // =========================================================================

  Widget _buildControlsTab(Ew85Controller ctrl) {
    final s = ctrl.state;
    final detail = s.voiceDetails[s.ancMode.code];
    final showGainSliders = s.ancMode != AncMode.normal &&
        detail != null &&
        (detail.leftMax > 0 || detail.rightMax > 0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        if (ctrl.statusError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withOpacity(0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: const Color(0xFFEF4444).withOpacity(0.35)),
            ),
            child: Text(
              ctrl.statusError!,
              style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
            ),
          ),
        if (!ctrl.isReady)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF00D2FF).withOpacity(0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: const Color(0xFF00D2FF).withOpacity(0.28)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded,
                    color: Color(0xFF00D2FF), size: 18),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Chưa kết nối tai nghe. Bấm "Kết nối" hoặc bật Demo để trải nghiệm.',
                    style: TextStyle(fontSize: 12.5, color: Colors.white70),
                  ),
                ),
                TextButton(
                  onPressed: () => ctrl.setDemoMode(true),
                  child: const Text('Demo'),
                ),
              ],
            ),
          ),
        BatteryVisualCard(
          controller: ctrl,
          onScanPressed: _openScanSheet,
        ),
        const SizedBox(height: 18),

        // ANC / Noise Control
        _SectionCard(
          title: 'Kiểm soát tiếng ồn (ANC)',
          subtitle: s.ancMode.description,
          child: Column(
            children: [
              Row(
                children: AncMode.values.map((mode) {
                  final active = s.ancMode == mode;
                  final accent = mode == AncMode.anc
                      ? const Color(0xFF10B981)
                      : mode == AncMode.transparency
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF64748B);
                  final icon = mode == AncMode.anc
                      ? Icons.noise_control_off_rounded
                      : mode == AncMode.transparency
                          ? Icons.hearing_rounded
                          : Icons.do_not_disturb_on_outlined;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _safeRun(() => ctrl.setAncMode(mode)),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: active
                                ? accent.withOpacity(0.22)
                                : Colors.white.withOpacity(0.04),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: active ? accent : Colors.white10,
                              width: active ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(icon,
                                  color: active ? accent : Colors.white54,
                                  size: 24),
                              const SizedBox(height: 6),
                              Text(
                                mode == AncMode.anc
                                    ? 'Chống ồn'
                                    : mode == AncMode.transparency
                                        ? 'Xuyên âm'
                                        : 'Tắt',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: active ? Colors.white : Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (showGainSliders) ...[
                const SizedBox(height: 16),
                _GainSliderRow(
                  label: 'Mức độ Tai Trái',
                  value: detail.leftCurrent.toDouble(),
                  max: detail.leftMax.toDouble(),
                  onChanged: (v) => _safeRun(() => ctrl.setAncGains(
                      s.ancMode, v.round(), detail.rightCurrent)),
                ),
                const SizedBox(height: 6),
                _GainSliderRow(
                  label: 'Mức độ Tai Phải',
                  value: detail.rightCurrent.toDouble(),
                  max: detail.rightMax.toDouble(),
                  onChanged: (v) => _safeRun(() => ctrl.setAncGains(
                      s.ancMode, detail.leftCurrent, v.round())),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Audio & Smart Features
        _SectionCard(
          title: 'Tính năng âm thanh & thông minh',
          child: Column(
            children: [
              _FeatureSwitchTile(
                icon: Icons.sports_esports_rounded,
                iconColor: const Color(0xFF8B5CF6),
                title: 'Chế độ chơi game (Low Latency)',
                subtitle: 'Giảm độ trễ âm thanh khi chơi game / xem phim',
                value: s.gameMode,
                onChanged: (v) => _safeRun(() => ctrl.setGameMode(v)),
              ),
              const Divider(color: Colors.white10, height: 1),
              _FeatureSwitchTile(
                icon: Icons.surround_sound_rounded,
                iconColor: const Color(0xFF00D2FF),
                title: 'Âm thanh không gian (Spatial Audio)',
                subtitle: 'Hiệu ứng âm trường vòm 3D rộng hơn',
                value: s.spatialAudio,
                onChanged: (v) => _safeRun(() => ctrl.setSpatialAudio(v)),
              ),
              const Divider(color: Colors.white10, height: 1),
              _FeatureSwitchTile(
                icon: Icons.sensors_rounded,
                iconColor: const Color(0xFF10B981),
                title: 'Phát hiện đeo tai (In-Ear Detect)',
                subtitle: 'Tự động dừng nhạc khi tháo tai nghe',
                value: s.inEarDetection,
                onChanged: (v) => _safeRun(() => ctrl.setInEarDetection(v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Microphone Channel
        _SectionCard(
          title: 'Kênh Micro đàm thoại',
          child: SegmentedButton<int>(
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return const Color(0xFF00D2FF).withOpacity(0.22);
                }
                return Colors.white.withOpacity(0.04);
              }),
              foregroundColor: WidgetStateProperty.all(Colors.white),
            ),
            segments: const [
              ButtonSegment(value: 1, label: Text('Tự động')),
              ButtonSegment(value: 2, label: Text('Tai Trái')),
              ButtonSegment(value: 3, label: Text('Tai Phải')),
            ],
            selected: {s.micChannel.clamp(1, 3)},
            onSelectionChanged: (sel) =>
                _safeRun(() => ctrl.setMicChannel(sel.first)),
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 2: 10-BAND EQUALIZER
  // =========================================================================

  Widget _buildEqTab(Ew85Controller ctrl) {
    final s = ctrl.state;
    final gains = s.eqGains.length == 10 ? s.eqGains : List<int>.filled(10, 0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _SectionCard(
          title: 'Chế độ âm thanh (EQ)',
          subtitle: '10 dải tần (-12 dB đến +12 dB) đồng bộ trực tiếp vào chip JL',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: Ew85Controller.eqPresets.map((preset) {
                  final selected = s.eqPresetIndex == preset.id;
                  return ChoiceChip(
                    label: Text(preset.name),
                    selected: selected,
                    selectedColor: const Color(0xFF00D2FF),
                    backgroundColor: Colors.white.withOpacity(0.06),
                    labelStyle: TextStyle(
                      color:
                          selected ? const Color(0xFF0B0F19) : Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) =>
                        _safeRun(() => ctrl.applyEqPreset(preset)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Container(
                height: 150,
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white10),
                ),
                child: CustomPaint(
                  painter: EqCurvePainter(gains: gains),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 225,
                child: Row(
                  children: List.generate(10, (i) {
                    return Expanded(
                      child: Column(
                        children: [
                          Text(
                            '${gains[i] > 0 ? '+' : ''}${gains[i]}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF00D2FF),
                            ),
                          ),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 7),
                                  overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 12),
                                ),
                                child: Slider(
                                  value: gains[i].toDouble().clamp(-12, 12),
                                  min: -12,
                                  max: 12,
                                  divisions: 24,
                                  activeColor: const Color(0xFF00D2FF),
                                  inactiveColor: Colors.white12,
                                  onChanged: (v) => _safeRun(
                                      () => ctrl.setEqBand(i, v.round())),
                                ),
                              ),
                            ),
                          ),
                          Text(
                            Ew85Controller.eqBandLabels[i],
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white54,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _safeRun(
                      () => ctrl.applyEqPreset(Ew85Controller.eqPresets.first)),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Đặt lại phẳng (0 dB)'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 3: TOUCH GESTURES
  // =========================================================================

  Widget _buildTouchTab(Ew85Controller ctrl) {
    final s = ctrl.state;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _SectionCard(
          title: 'Tùy chỉnh thao tác cảm ứng',
          subtitle: 'Chọn tai nghe để gán chức năng chạm 1, 2, 3 lần hoặc nhấn giữ',
          child: Column(
            children: [
              SegmentedButton<int>(
                style: ButtonStyle(
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return const Color(0xFF00D2FF).withOpacity(0.22);
                    }
                    return Colors.white.withOpacity(0.04);
                  }),
                  foregroundColor: WidgetStateProperty.all(Colors.white),
                ),
                segments: const [
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.earbuds_rounded),
                    label: Text('Tai Trái (L)'),
                  ),
                  ButtonSegment(
                    value: 2,
                    icon: Icon(Icons.earbuds_rounded),
                    label: Text('Tai Phải (R)'),
                  ),
                ],
                selected: {_selectedEar},
                onSelectionChanged: (sel) =>
                    setState(() => _selectedEar = sel.first),
              ),
              const SizedBox(height: 14),
              ...KeyAction.values.map((action) {
                final currentFn = s.keyMappings['$_selectedEar-${action.code}'] ??
                    KeyFunction.none;
                return Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            const Color(0xFF00D2FF).withOpacity(0.14),
                        child: Text(
                          '${action.code}x',
                          style: const TextStyle(
                            color: Color(0xFF00D2FF),
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      title: Text(
                        action.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        currentFn.label,
                        style: const TextStyle(color: Color(0xFF00D2FF)),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded,
                          color: Colors.white38),
                      onTap: () =>
                          _pickKeyFunction(ctrl, _selectedEar, action, currentFn),
                    ),
                    if (action != KeyAction.values.last)
                      const Divider(color: Colors.white10, height: 1),
                  ],
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickKeyFunction(
    Ew85Controller ctrl,
    int ear,
    KeyAction action,
    KeyFunction current,
  ) async {
    final chosen = await showModalBottomSheet<KeyFunction>(
      context: context,
      backgroundColor: const Color(0xFF141B2D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 14),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                '${ear == 1 ? 'Tai Trái' : 'Tai Phải'} • ${action.label}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const Divider(color: Colors.white12),
            ...KeyFunction.values.map((fn) {
              final selected = fn == current;
              return ListTile(
                title: Text(
                  fn.label,
                  style: TextStyle(
                    color: selected ? const Color(0xFF00D2FF) : Colors.white,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                trailing: selected
                    ? const Icon(Icons.check_rounded, color: Color(0xFF00D2FF))
                    : null,
                onTap: () => Navigator.pop(ctx, fn),
              );
            }),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await _safeRun(() => ctrl.setKeyFunction(ear, action, chosen));
    }
  }

  // =========================================================================
  // TAB 4: DEVICE SETTINGS, FIND MY, LED, RENAME, LAB
  // =========================================================================

  Widget _buildDeviceTab(Ew85Controller ctrl) {
    final s = ctrl.state;
    final currentLedEffect =
        s.ledMappings[_selectedLedScene.code] ?? LedEffect.allOff;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        // Find my earbuds
        _SectionCard(
          title: 'Tìm tai nghe (Find My EW85)',
          subtitle: 'Phát âm thanh bíp tần số cao để định vị tai nghe thất lạc',
          child: Row(
            children: [
              Expanded(
                child: _FindButton(
                  label: 'Tai Trái',
                  active: ctrl.isFindingLeft,
                  onTap: () => _safeRun(() => ctrl.toggleFindEarbud(way: 1)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FindButton(
                  label: 'Cả hai',
                  active: ctrl.isFindingLeft && ctrl.isFindingRight,
                  onTap: () => _safeRun(() => ctrl.toggleFindEarbud(way: 0)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FindButton(
                  label: 'Tai Phải',
                  active: ctrl.isFindingRight,
                  onTap: () => _safeRun(() => ctrl.toggleFindEarbud(way: 2)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Device customization
        _SectionCard(
          title: 'Cài đặt thiết bị',
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_rounded, color: Color(0xFF00D2FF)),
                title: const Text('Đổi tên Bluetooth',
                    style: TextStyle(color: Colors.white)),
                subtitle: Text(s.name,
                    style: const TextStyle(color: Colors.white60)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: Colors.white38),
                onTap: () => _showRenameDialog(ctrl),
              ),
              const Divider(color: Colors.white10, height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.translate_rounded,
                    color: Color(0xFF10B981)),
                title: const Text('Ngôn ngữ giọng nói tai nghe',
                    style: TextStyle(color: Colors.white)),
                subtitle: Text(
                  s.language == 'zh' ? 'Tiếng Trung (中文)' : 'Tiếng Anh (English)',
                  style: const TextStyle(color: Colors.white60),
                ),
                trailing: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('EN')),
                    ButtonSegment(value: 'zh', label: Text('ZH')),
                  ],
                  selected: {s.language == 'zh' ? 'zh' : 'en'},
                  onSelectionChanged: (sel) =>
                      _safeRun(() => ctrl.setLanguage(sel.first)),
                ),
              ),
              const Divider(color: Colors.white10, height: 1),
              _FeatureSwitchTile(
                icon: Icons.open_in_new_rounded,
                iconColor: const Color(0xFF00D2FF),
                title: 'Tự động hiện Pop-up khi mở nắp',
                subtitle: 'Hiển thị cửa sổ pin & kết nối nhanh khi gần EW85',
                value: ctrl.autoPopupEnabled,
                onChanged: ctrl.setAutoPopup,
              ),
              const Divider(color: Colors.white10, height: 1),
              _FeatureSwitchTile(
                icon: Icons.settings_ethernet_rounded,
                iconColor: const Color(0xFFF59E0B),
                title: 'Chế độ ANC Vendor (0xF0)',
                subtitle:
                    'Bật nếu firmware EW85 dùng lệnh custom AA F0 D7 thay cho SysInfo',
                value: ctrl.useVendorAncFallback,
                onChanged: ctrl.setVendorAncFallback,
              ),
              const Divider(color: Colors.white10, height: 1),
              _FeatureSwitchTile(
                icon: Icons.science_rounded,
                iconColor: const Color(0xFFA855F7),
                title: 'Chế độ Demo (Xem trước giao diện)',
                subtitle: 'Thử toàn bộ giao diện khi chưa cầm tai nghe',
                value: ctrl.demoMode,
                onChanged: ctrl.setDemoMode,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // LED Settings
        _SectionCard(
          title: 'Đèn LED trạng thái',
          child: Column(
            children: [
              DropdownButtonFormField<LedScene>(
                value: _selectedLedScene,
                dropdownColor: const Color(0xFF1A2236),
                decoration: const InputDecoration(
                  labelText: 'Trạng thái',
                  border: OutlineInputBorder(),
                ),
                items: LedScene.values
                    .map((sc) => DropdownMenuItem(
                          value: sc,
                          child: Text(sc.label),
                        ))
                    .toList(),
                onChanged: (sc) {
                  if (sc != null) setState(() => _selectedLedScene = sc);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<LedEffect>(
                value: currentLedEffect,
                dropdownColor: const Color(0xFF1A2236),
                decoration: const InputDecoration(
                  labelText: 'Hiệu ứng đèn',
                  border: OutlineInputBorder(),
                ),
                items: LedEffect.values
                    .map((ef) => DropdownMenuItem(
                          value: ef,
                          child: Text(ef.label),
                        ))
                    .toList(),
                onChanged: (ef) {
                  if (ef != null) {
                    _safeRun(() => ctrl.setLedSetting(_selectedLedScene, ef));
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Reboot & Actions
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: ctrl.triggerPopupPreview,
                icon: const Icon(Icons.bolt_rounded),
                label: const Text('Test Pop-up'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444)),
                onPressed: () => _safeRun(ctrl.rebootEarbuds),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Khởi động lại'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Raw RCSP Inspector
        _SectionCard(
          title: 'BLE RCSP Console (Debug)',
          subtitle: 'Gửi khung HEX trực tiếp qua AE01 & xem phản hồi AE02',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rawHexCtrl,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 12.5),
                      decoration: const InputDecoration(
                        hintText: 'VD: FE DC BA C0 C1 00 05 01 FF FF FF FF EF',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () =>
                        _safeRun(() => ctrl.sendRawHex(_rawHexCtrl.text)),
                    child: const Text('Gửi'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${ctrl.logs.length} sự kiện',
                    style:
                        const TextStyle(fontSize: 11.5, color: Colors.white54),
                  ),
                  TextButton(
                    onPressed: ctrl.clearLogs,
                    child: const Text('Xóa log'),
                  ),
                ],
              ),
              Container(
                height: 150,
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ctrl.logs.isEmpty
                    ? const Center(
                        child: Text('Chưa có log BLE',
                            style: TextStyle(color: Colors.white38)),
                      )
                    : ListView.builder(
                        itemCount: ctrl.logs.length,
                        itemBuilder: (_, i) {
                          final entry = ctrl.logs[i];
                          final c = entry.direction == 'TX'
                              ? const Color(0xFF00D2FF)
                              : entry.direction == 'RX'
                                  ? const Color(0xFF10B981)
                                  : entry.direction == 'ERR'
                                      ? const Color(0xFFEF4444)
                                      : Colors.white60;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '[${entry.direction}] ${entry.message}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: c,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showRenameDialog(Ew85Controller ctrl) async {
    final textCtrl = TextEditingController(text: ctrl.state.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141B2D),
        title: const Text('Đổi tên Bluetooth'),
        content: TextField(
          controller: textCtrl,
          maxLength: 28,
          decoration: const InputDecoration(
            hintText: 'Nhập tên mới (VD: Hoco EW85 Pro)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textCtrl.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (result != null && result.trim().isNotEmpty) {
      await _safeRun(() => ctrl.renameDevice(result));
    }
  }

  Future<void> _safeRun(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF141B2D),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(fontSize: 12.5, color: Colors.white54),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _FeatureSwitchTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _FeatureSwitchTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: CircleAvatar(
        backgroundColor: iconColor.withOpacity(0.16),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
      value: value,
      activeColor: const Color(0xFF00D2FF),
      onChanged: onChanged,
    );
  }
}

class _GainSliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  const _GainSliderRow({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeMax = max > 0 ? max : 100.0;
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: Colors.white70),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(0, safeMax),
            min: 0,
            max: safeMax,
            activeColor: const Color(0xFF00D2FF),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            '${value.round()}',
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

class _FindButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FindButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        backgroundColor: active
            ? const Color(0xFFEF4444).withOpacity(0.24)
            : Colors.white.withOpacity(0.06),
        foregroundColor: active ? const Color(0xFFFCA5A5) : Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: active ? const Color(0xFFEF4444) : Colors.white10,
          ),
        ),
      ),
      onPressed: onTap,
      child: Column(
        children: [
          Icon(
            active ? Icons.volume_up_rounded : Icons.notifications_active_outlined,
            size: 20,
          ),
          const SizedBox(height: 4),
          Text(
            active ? 'Dừng ($label)' : label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
