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
  int _selectedEar = 1;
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
          backgroundColor: const Color(0xFFF7F8FA),
          appBar: AppBar(
            backgroundColor: const Color(0xFFF7F8FA),
            elevation: 0,
            title: const Text(
              'Aether',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: Color(0xFF111827),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Pop-up kết nối',
                onPressed: ctrl.triggerPopupPreview,
                icon: const Icon(Icons.layers_outlined,
                    color: Color(0xFF111827)),
              ),
              if (ctrl.phase == ConnectionPhase.connected)
                IconButton(
                  tooltip: 'Ngắt kết nối',
                  onPressed: () => ctrl.disconnect(),
                  icon: const Icon(Icons.bluetooth_connected_rounded,
                      color: Color(0xFF16A34A)),
                )
              else
                IconButton(
                  tooltip: 'Ghép đôi BLE',
                  onPressed: _openScanSheet,
                  icon: const Icon(Icons.bluetooth_searching_rounded,
                      color: Color(0xFF111827)),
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
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: NavigationBar(
              selectedIndex: _tabIndex,
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              indicatorColor: const Color(0xFFF3F4F6),
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.tune_rounded, color: Color(0xFF9CA3AF)),
                  selectedIcon:
                      Icon(Icons.tune_rounded, color: Color(0xFF111827)),
                  label: 'Điều khiển',
                ),
                NavigationDestination(
                  icon: Icon(Icons.equalizer_rounded, color: Color(0xFF9CA3AF)),
                  selectedIcon:
                      Icon(Icons.equalizer_rounded, color: Color(0xFF111827)),
                  label: 'Equalizer',
                ),
                NavigationDestination(
                  icon: Icon(Icons.touch_app_outlined, color: Color(0xFF9CA3AF)),
                  selectedIcon:
                      Icon(Icons.touch_app_rounded, color: Color(0xFF111827)),
                  label: 'Cảm ứng',
                ),
                NavigationDestination(
                  icon: Icon(Icons.earbuds_outlined, color: Color(0xFF9CA3AF)),
                  selectedIcon:
                      Icon(Icons.earbuds_rounded, color: Color(0xFF111827)),
                  label: 'Thiết bị',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // =========================================================================
  // TAB 1: CONTROLS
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
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Text(
              ctrl.statusError!,
              style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12.5),
            ),
          ),
        if (!ctrl.isReady)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded,
                    color: Color(0xFF6B7280), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ctrl.savedDeviceId != null
                        ? 'Đã lưu ${ctrl.savedDeviceName ?? "tai nghe"}. Mở nắp để tự kết nối.'
                        : 'Chưa ghép đôi. Bấm "Ghép đôi" hoặc thử Demo.',
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xFF4B5563)),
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
        const SizedBox(height: 16),

        // Noise Control
        _SectionCard(
          title: 'Kiểm soát tiếng ồn',
          subtitle: s.ancMode.description,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: AncMode.values.map((mode) {
                    final active = s.ancMode == mode;
                    final icon = mode == AncMode.anc
                        ? Icons.noise_control_off_rounded
                        : mode == AncMode.transparency
                            ? Icons.hearing_rounded
                            : Icons.do_not_disturb_on_outlined;

                    return Expanded(
                      child: GestureDetector(
                        onTap: () => _safeRun(() => ctrl.setAncMode(mode)),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: active ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: active
                                ? const [
                                    BoxShadow(
                                      color: Color(0x12000000),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Column(
                            children: [
                              Icon(
                                icon,
                                color: active
                                    ? const Color(0xFF111827)
                                    : const Color(0xFF9CA3AF),
                                size: 22,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                mode == AncMode.anc
                                    ? 'Chống ồn'
                                    : mode == AncMode.transparency
                                        ? 'Xuyên âm'
                                        : 'Tắt',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: active
                                      ? const Color(0xFF111827)
                                      : const Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (showGainSliders) ...[
                const SizedBox(height: 16),
                _GainSliderRow(
                  label: 'Mức độ Trái',
                  value: detail.leftCurrent.toDouble(),
                  max: detail.leftMax.toDouble(),
                  onChanged: (v) => _safeRun(() => ctrl.setAncGains(
                      s.ancMode, v.round(), detail.rightCurrent)),
                ),
                const SizedBox(height: 4),
                _GainSliderRow(
                  label: 'Mức độ Phải',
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
          title: 'Âm thanh & Cảm biến',
          child: Column(
            children: [
              _FeatureSwitchTile(
                icon: Icons.sports_esports_outlined,
                title: 'Chế độ chơi game',
                subtitle: 'Độ trễ thấp khi chơi game hoặc xem phim',
                value: s.gameMode,
                onChanged: (v) => _safeRun(() => ctrl.setGameMode(v)),
              ),
              const Divider(height: 1),
              _FeatureSwitchTile(
                icon: Icons.surround_sound_outlined,
                title: 'Âm thanh không gian',
                subtitle: 'Mở rộng âm trường vòm',
                value: s.spatialAudio,
                onChanged: (v) => _safeRun(() => ctrl.setSpatialAudio(v)),
              ),
              const Divider(height: 1),
              _FeatureSwitchTile(
                icon: Icons.sensors_rounded,
                title: 'Phát hiện đeo tai',
                subtitle: 'Tự dừng nhạc khi tháo tai nghe',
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
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              style: _segmentedStyle(),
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
          title: 'Equalizer',
          subtitle: '10 dải tần (-12 dB đến +12 dB)',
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
                    showCheckmark: false,
                    selectedColor: const Color(0xFF111827),
                    backgroundColor: const Color(0xFFF3F4F6),
                    side: BorderSide.none,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : const Color(0xFF374151),
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) =>
                        _safeRun(() => ctrl.applyEqPreset(preset)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Container(
                height: 148,
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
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
                              color: Color(0xFF111827),
                            ),
                          ),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2.5,
                                  thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 6.5),
                                  overlayShape: const RoundSliderOverlayShape(
                                      overlayRadius: 12),
                                ),
                                child: Slider(
                                  value: gains[i].toDouble().clamp(-12, 12),
                                  min: -12,
                                  max: 12,
                                  divisions: 24,
                                  activeColor: const Color(0xFF111827),
                                  inactiveColor: const Color(0xFFE5E7EB),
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
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _safeRun(
                      () => ctrl.applyEqPreset(Ew85Controller.eqPresets.first)),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Đặt lại (0 dB)'),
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
          title: 'Tùy chỉnh cảm ứng',
          subtitle: 'Gán thao tác riêng cho từng bên tai nghe',
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  style: _segmentedStyle(),
                  segments: const [
                    ButtonSegment(value: 1, label: Text('Tai Trái (L)')),
                    ButtonSegment(value: 2, label: Text('Tai Phải (R)')),
                  ],
                  selected: {_selectedEar},
                  onSelectionChanged: (sel) =>
                      setState(() => _selectedEar = sel.first),
                ),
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
                        backgroundColor: const Color(0xFFF3F4F6),
                        child: Text(
                          '${action.code}x',
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      title: Text(
                        action.label,
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        currentFn.label,
                        style: const TextStyle(color: Color(0xFF6B7280)),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded,
                          color: Color(0xFF9CA3AF)),
                      onTap: () =>
                          _pickKeyFunction(ctrl, _selectedEar, action, currentFn),
                    ),
                    if (action != KeyAction.values.last) const Divider(height: 1),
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
      backgroundColor: Colors.white,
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
                  color: Color(0xFF111827),
                ),
              ),
            ),
            const Divider(),
            ...KeyFunction.values.map((fn) {
              final selected = fn == current;
              return ListTile(
                title: Text(
                  fn.label,
                  style: TextStyle(
                    color: const Color(0xFF111827),
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
                trailing: selected
                    ? const Icon(Icons.check_rounded, color: Color(0xFF111827))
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
  // TAB 4: DEVICE SETTINGS & LAB
  // =========================================================================

  Widget _buildDeviceTab(Ew85Controller ctrl) {
    final s = ctrl.state;
    final currentLedEffect =
        s.ledMappings[_selectedLedScene.code] ?? LedEffect.allOff;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _SectionCard(
          title: 'Tìm tai nghe',
          subtitle: 'Phát âm thanh định vị tai nghe khi thất lạc',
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

        _SectionCard(
          title: 'Cài đặt thiết bị',
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_outlined,
                    color: Color(0xFF111827)),
                title: const Text('Đổi tên Bluetooth',
                    style: TextStyle(
                        color: Color(0xFF111827), fontWeight: FontWeight.w600)),
                subtitle: Text(s.name,
                    style: const TextStyle(color: Color(0xFF6B7280))),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF9CA3AF)),
                onTap: () => _showRenameDialog(ctrl),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.translate_rounded,
                    color: Color(0xFF111827)),
                title: const Text('Ngôn ngữ thông báo',
                    style: TextStyle(
                        color: Color(0xFF111827), fontWeight: FontWeight.w600)),
                subtitle: Text(
                  s.language == 'zh' ? 'Tiếng Trung' : 'Tiếng Anh',
                  style: const TextStyle(color: Color(0xFF6B7280)),
                ),
                trailing: SegmentedButton<String>(
                  style: _segmentedStyle(),
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('EN')),
                    ButtonSegment(value: 'zh', label: Text('ZH')),
                  ],
                  selected: {s.language == 'zh' ? 'zh' : 'en'},
                  onSelectionChanged: (sel) =>
                      _safeRun(() => ctrl.setLanguage(sel.first)),
                ),
              ),
              const Divider(height: 1),
              _FeatureSwitchTile(
                icon: Icons.autorenew_rounded,
                title: 'Tự động kết nối khi mở app',
                subtitle: 'Ghi nhớ thiết bị BLE đã pair và tự nối lại',
                value: ctrl.autoConnectEnabled,
                onChanged: ctrl.setAutoConnect,
              ),
              const Divider(height: 1),
              _FeatureSwitchTile(
                icon: Icons.layers_outlined,
                title: 'Pop-up kết nối nhanh',
                subtitle: 'Hiển thị cửa sổ pin khi mở nắp tai nghe',
                value: ctrl.autoPopupEnabled,
                onChanged: ctrl.setAutoPopup,
              ),
              const Divider(height: 1),
              _FeatureSwitchTile(
                icon: Icons.settings_ethernet_rounded,
                title: 'Chế độ ANC Vendor (0xF0)',
                subtitle: 'Dùng nếu firmware dùng lệnh AA F0 D7',
                value: ctrl.useVendorAncFallback,
                onChanged: ctrl.setVendorAncFallback,
              ),
              const Divider(height: 1),
              _FeatureSwitchTile(
                icon: Icons.visibility_outlined,
                title: 'Chế độ Demo',
                subtitle: 'Xem trước giao diện không cần tai nghe',
                value: ctrl.demoMode,
                onChanged: ctrl.setDemoMode,
              ),
              if (ctrl.savedDeviceId != null) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.link_off_rounded,
                      color: Color(0xFFDC2626)),
                  title: const Text('Quên thiết bị đã lưu',
                      style: TextStyle(
                          color: Color(0xFFDC2626),
                          fontWeight: FontWeight.w600)),
                  subtitle: Text(ctrl.savedDeviceName ?? ctrl.savedDeviceId!,
                      style: const TextStyle(color: Color(0xFF6B7280))),
                  onTap: () => ctrl.forgetSavedDevice(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        _SectionCard(
          title: 'Đèn LED trạng thái',
          child: Column(
            children: [
              DropdownButtonFormField<LedScene>(
                value: _selectedLedScene,
                dropdownColor: Colors.white,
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
                dropdownColor: Colors.white,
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

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF111827),
                  side: const BorderSide(color: Color(0xFFE5E7EB)),
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: ctrl.triggerPopupPreview,
                icon: const Icon(Icons.layers_outlined, size: 18),
                label: const Text('Xem Pop-up'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                  side: const BorderSide(color: Color(0xFFFECACA)),
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => _safeRun(ctrl.rebootEarbuds),
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Khởi động lại'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        _SectionCard(
          title: 'BLE Console',
          subtitle: 'Gửi khung HEX & xem log kết nối',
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
                        hintText: 'FE DC BA C0 C1 00 05 01 FF FF FF FF EF',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF111827),
                    ),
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
                    style: const TextStyle(
                        fontSize: 11.5, color: Color(0xFF6B7280)),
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
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: ctrl.logs.isEmpty
                    ? const Center(
                        child: Text('Chưa có log BLE',
                            style: TextStyle(color: Color(0xFF9CA3AF))),
                      )
                    : ListView.builder(
                        itemCount: ctrl.logs.length,
                        itemBuilder: (_, i) {
                          final entry = ctrl.logs[i];
                          final c = entry.direction == 'TX'
                              ? const Color(0xFF1D4ED8)
                              : entry.direction == 'RX'
                                  ? const Color(0xFF15803D)
                                  : entry.direction == 'ERR'
                                      ? const Color(0xFFB91C1C)
                                      : const Color(0xFF4B5563);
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

  ButtonStyle _segmentedStyle() {
    return ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const Color(0xFF111827);
        }
        return const Color(0xFFF9FAFB);
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.white;
        }
        return const Color(0xFF374151);
      }),
      side: WidgetStateProperty.all(
        const BorderSide(color: Color(0xFFE5E7EB)),
      ),
    );
  }

  Future<void> _showRenameDialog(Ew85Controller ctrl) async {
    final textCtrl = TextEditingController(text: ctrl.state.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('Đổi tên Bluetooth'),
        content: TextField(
          controller: textCtrl,
          maxLength: 28,
          decoration: const InputDecoration(hintText: 'Nhập tên mới'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF111827)),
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
          backgroundColor: const Color(0xFF111827),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111827),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7280)),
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
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _FeatureSwitchTile({
    required this.icon,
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
        backgroundColor: const Color(0xFFF3F4F6),
        child: Icon(icon, color: const Color(0xFF111827), size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF111827),
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
      ),
      value: value,
      activeColor: const Color(0xFF111827),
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
          width: 100,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(0, safeMax),
            min: 0,
            max: safeMax,
            activeColor: const Color(0xFF111827),
            inactiveColor: const Color(0xFFE5E7EB),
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
              color: Color(0xFF111827),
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
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor:
            active ? const Color(0xFF111827) : const Color(0xFFF9FAFB),
        foregroundColor: active ? Colors.white : const Color(0xFF111827),
        side: BorderSide(
          color: active ? const Color(0xFF111827) : const Color(0xFFE5E7EB),
        ),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onTap,
      child: Column(
        children: [
          Icon(
            active
                ? Icons.volume_up_rounded
                : Icons.notifications_none_rounded,
            size: 20,
          ),
          const SizedBox(height: 4),
          Text(
            active ? 'Dừng' : label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
