import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Opens the settings in the look of the app.
Future<void> showSettingsSheet(BuildContext context, SettingsSheet sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => sheet,
    );

/// One line of the permissions card.
typedef PermissionState = ({String name, String value, bool enough});

/// Android manufacturer autostart/battery guidance and launcher shown in the permissions card.
typedef OemBatteryGuide = ({
  String instructions,
  Future<void> Function() onOpen,
});

/// Native engine build label shown in the settings sheet.
typedef EngineBuildSummary = ({
  String version,
  String commit,
  String commitMessage,
});

/// The engine settings a tester is most likely to try. The engine keeps them; this sheet only shows and changes them.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    required this.config,
    required this.onSave,
    required this.onShareReport,
    required this.permissions,
    required this.onOpenPhoneSettings,
    this.isAndroid = false,
    this.storedCount,
    this.onResetDefaults,
    this.onUploadNow,
    this.onClearLocations,
    this.oemBattery,
    this.buildInfo,
    super.key,
  });

  /// What the phone allows right now, and whether that is all the app needs.
  final Future<List<PermissionState>> Function() permissions;
  final Future<void> Function() onOpenPhoneSettings;

  /// Shows Android-only engine switches (`enableSignificantMotion`, `directGps`, `keepAwakeOnWifi`,
  /// `preferGpsOverNetwork`).
  final bool isAndroid;

  /// Number of points currently stored in the engine's outbox.
  final int? storedCount;

  /// Restores the app's default tracking settings.
  final Future<void> Function()? onResetDefaults;

  /// Triggers an immediate outbox upload attempt.
  final Future<void> Function()? onUploadNow;

  /// Deletes all stored locations and clears the drawn trail (called after user confirmation).
  final Future<void> Function()? onClearLocations;

  /// Optional Android phone-maker autostart/battery instructions and settings button.
  final OemBatteryGuide? oemBattery;

  /// Optional native engine version, git commit SHA, and commit subject.
  final EngineBuildSummary? buildInfo;

  /// The config in effect, from `BgEngine.getConfig()`.
  final Map<String, Object?> config;

  /// Applies the changed settings. A thrown error is shown and keeps the sheet open.
  final Future<void> Function(Map<String, Object?> changes) onSave;
  final Future<void> Function() onShareReport;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late final _url = TextEditingController(
    text: widget.config['url'] as String? ?? '',
  );
  final _changes = <String, Object?>{};
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Object? _value(String key) =>
      _changes.containsKey(key) ? _changes[key] : widget.config[key];

  void _set(String key, Object value) => setState(() {
    // Back to what it was: nothing to save.
    if (widget.config[key] == value) {
      _changes.remove(key);
    } else {
      _changes[key] = value;
    }
  });

  Future<void> _run(
    Future<void> Function() action, {
    bool close = false,
  }) async {
    setState(() => _error = null);
    try {
      await action();
      if (close && mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Widget _choice<T extends Object>(
    String title,
    String key,
    Map<T, String> options,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Label(title),
      const SizedBox(height: 4),
      _Segments<T>(
        options: options,
        selected: _value(key),
        onSelected: (value) => _set(key, value),
      ),
    ],
  );

  Future<void> _confirmClear() async {
    final onClear = widget.onClearLocations;
    if (onClear == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear trail?'),
        content: const Text(
          'This deletes every recorded point on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.hotCoral),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _run(onClear, close: true);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    // Above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Header(
          onReset: widget.onResetDefaults == null
              ? null
              : () => _run(widget.onResetDefaults!, close: true),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _Card(
                  spacing: 10,
                  children: [
                    _choice('ACCURACY', 'desiredAccuracy', {
                      'high': 'High',
                      'medium': 'Medium',
                      'low': 'Low',
                    }),
                    _choice('INTERVAL', 'locationUpdateIntervalMs', {
                      1000: '1 s',
                      5000: '5 s',
                      10000: '10 s',
                      30000: '30 s',
                    }),
                    _choice('DISTANCE FILTER', 'distanceFilter', {
                      5.0: '5 m',
                      10.0: '10 m',
                      15.0: '15 m',
                      30.0: '30 m',
                      50.0: '50 m',
                    }),
                    _choice('STATIONARY RADIUS', 'stationaryRadius', {
                      30.0: '30 m',
                      50.0: '50 m',
                      100.0: '100 m',
                      150.0: '150 m',
                      200.0: '200 m',
                    }),
                    _choice('STOP TIMEOUT', 'stopTimeoutMs', {
                      30000: '30 s',
                      60000: '1 min',
                      180000: '3 min',
                      300000: '5 min',
                    }),
                    _choice('MAX ACCURACY', 'maxAccuracy', {
                      30.0: '30 m',
                      50.0: '50 m',
                      100.0: '100 m',
                      150.0: '150 m',
                    }),
                  ],
                ),
                _Card(
                  spacing: 0,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: _Label('BEHAVIOR'),
                    ),
                    _SwitchRow(
                      title: 'Activity recognition',
                      value: _value('enableActivityRecognition') == true,
                      onChanged: (on) =>
                          _set('enableActivityRecognition', on),
                    ),
                    if (widget.isAndroid) ...[
                      _SwitchRow(
                        title: 'Significant motion (sns_smd)',
                        value: _value('enableSignificantMotion') != false,
                        onChanged: (on) =>
                            _set('enableSignificantMotion', on),
                      ),
                      _SwitchRow(
                        title: 'Direct GPS (high-accuracy trips)',
                        value: _value('directGps') == true,
                        onChanged: (on) => _set('directGps', on),
                      ),
                      _SwitchRow(
                        title: 'Keep awake on Wi-Fi',
                        value: _value('keepAwakeOnWifi') != false,
                        onChanged: (on) => _set('keepAwakeOnWifi', on),
                      ),
                      _SwitchRow(
                        title: 'Trust GPS over Wi-Fi location',
                        value: _value('preferGpsOverNetwork') != false,
                        onChanged: (on) => _set('preferGpsOverNetwork', on),
                      ),
                    ],
                    _SwitchRow(
                      title: 'Prevent suspend',
                      value: _value('preventSuspend') != false,
                      onChanged: (on) => _set('preventSuspend', on),
                    ),
                    _SwitchRow(
                      title: 'Disable stop detection',
                      value: _value('disableStopDetection') == true,
                      onChanged: (on) => _set('disableStopDetection', on),
                    ),
                    _SwitchRow(
                      title: 'Stop on terminate',
                      value: _value('stopOnTerminate') == true,
                      onChanged: (on) => _set('stopOnTerminate', on),
                    ),
                  ],
                ),
                _Card(
                  spacing: 8,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: _Label('SYNC & DATA')),
                        if (widget.storedCount case final count?)
                          Text(
                            count == 1 ? '1 pt' : '$count pts',
                            style: _metaStyle,
                          ),
                      ],
                    ),
                    TextField(
                      controller: _url,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      onChanged: (text) => _set('url', text.trim()),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        hintText: 'Upload URL (empty = local only)',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: Colors.black38,
                          fontWeight: FontWeight.w500,
                        ),
                        filled: true,
                        fillColor: AppColors.tileFill,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (widget.onUploadNow != null ||
                        widget.onClearLocations != null)
                      Row(
                        spacing: 8,
                        children: [
                          if (widget.onUploadNow case final onUploadNow?)
                            Expanded(
                              child: _CompactButton(
                                icon: Icons.cloud_upload_rounded,
                                label: 'UPLOAD NOW',
                                onPressed: () => _run(onUploadNow),
                              ),
                            ),
                          if (widget.onClearLocations != null)
                            Expanded(
                              child: _CompactButton(
                                icon: Icons.delete_outline_rounded,
                                label: 'CLEAR DATA',
                                color: AppColors.hotCoral,
                                onPressed: _confirmClear,
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                _PermissionsAndReportCard(
                  permissions: widget.permissions,
                  onOpen: () => _run(widget.onOpenPhoneSettings),
                  oemBattery: widget.oemBattery,
                  onOpenOemBattery: widget.oemBattery == null
                      ? null
                      : () => _run(widget.oemBattery!.onOpen),
                  logging: _value('debug') == true,
                  onLogging: (on) => _set('debug', on),
                  onShare: () => _run(widget.onShareReport),
                ),
                if (widget.buildInfo case final info?)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: SelectableText(
                      info.commitMessage.isEmpty
                          ? 'Engine ${info.version} (${info.commit})'
                          : 'Engine ${info.version} (${info.commit}) · ${info.commitMessage}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        _Footer(
          error: _error,
          onSave: _changes.isEmpty
              ? null
              : () => _run(() => widget.onSave(_changes), close: true),
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({this.onReset});

  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'Settings',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: AppColors.darkInk,
            ),
          ),
        ),
        if (onReset case final onReset?) ...[
          TextButton(
            onPressed: onReset,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.darkInk,
              backgroundColor: AppColors.tileFill,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('Reset'),
          ),
          const SizedBox(width: 6),
        ],
        IconButton(
          onPressed: () => Navigator.pop(context),
          tooltip: 'Close',
          icon: const Icon(
            Icons.close_rounded,
            size: 20,
            color: AppColors.darkInk,
          ),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.tileFill,
            fixedSize: const Size.square(36),
          ),
        ),
      ],
    ),
  );
}

/// Stays in reach below the scrolling part. Without a change there is nothing to save.
class _Footer extends StatelessWidget {
  const _Footer({required this.error, required this.onSave});

  final String? error;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: AppColors.tileBorder, width: 1)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  error,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.hotCoral,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            SizedBox(
              height: 44,
              child: ElevatedButton(
                onPressed: onSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.darkInk,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.tileFill,
                  disabledForegroundColor: Colors.black38,
                  elevation: 0,
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
                child: Text(onSave == null ? 'NO CHANGES' : 'SAVE CHANGES'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.spacing = 10});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.all(Radius.circular(16)),
      border: Border.fromBorderSide(
        BorderSide(color: AppColors.tileBorder, width: 1),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: spacing,
        children: children,
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.7,
      color: Colors.black45,
    ),
  );
}

/// One row of equally wide choices.
class _Segments<T extends Object> extends StatelessWidget {
  const _Segments({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final Map<T, String> options;
  final Object? selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.tileFill,
      borderRadius: BorderRadius.all(Radius.circular(11)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            Expanded(child: _segment(value, label, on: value == selected)),
        ],
      ),
    ),
  );

  Widget _segment(T value, String label, {required bool on}) => Semantics(
    button: true,
    selected: on,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelected(value),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: on ? AppColors.electricBlue : null,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
        child: SizedBox(
          height: 32,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : AppColors.darkInk,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _CompactButton extends StatelessWidget {
  const _CompactButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color = AppColors.electricBlue,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: const StadiumBorder(),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            Icon(icon, size: 16),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PermissionsAndReportCard extends StatefulWidget {
  const _PermissionsAndReportCard({
    required this.permissions,
    required this.onOpen,
    required this.logging,
    required this.onLogging,
    required this.onShare,
    this.oemBattery,
    this.onOpenOemBattery,
  });

  final Future<List<PermissionState>> Function() permissions;
  final VoidCallback onOpen;
  final OemBatteryGuide? oemBattery;
  final VoidCallback? onOpenOemBattery;
  final bool logging;
  final ValueChanged<bool> onLogging;
  final VoidCallback onShare;

  @override
  State<_PermissionsAndReportCard> createState() =>
      _PermissionsAndReportCardState();
}

class _PermissionsAndReportCardState extends State<_PermissionsAndReportCard> {
  late final AppLifecycleListener _lifecycle;
  List<PermissionState> _states = const [];

  @override
  void initState() {
    super.initState();
    // Coming back from the phone's settings may have changed them.
    _lifecycle = AppLifecycleListener(onResume: _load);
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final states = await widget.permissions();
    if (mounted) setState(() => _states = states);
  }

  @override
  Widget build(BuildContext context) => _Card(
    spacing: 8,
    children: [
      const _Label('PERMISSIONS & REPORT'),
      if (_states.isNotEmpty)
        Column(
          spacing: 4,
          children: [
            for (final state in _states)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      state.name,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkInk,
                      ),
                    ),
                  ),
                  Text(
                    state.value,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: state.enough
                          ? AppColors.okGreen
                          : AppColors.hotCoral,
                    ),
                  ),
                ],
              ),
          ],
        ),
      if (widget.oemBattery case final oem? when oem.instructions.isNotEmpty)
        Text(oem.instructions, style: _hintStyle),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: _CompactButton(
              icon: Icons.settings_rounded,
              label: 'APP SETTINGS',
              onPressed: widget.onOpen,
            ),
          ),
          if (widget.oemBattery != null)
            Expanded(
              child: _CompactButton(
                icon: Icons.battery_saver_rounded,
                label: 'BATTERY',
                onPressed: widget.onOpenOemBattery!,
              ),
            ),
        ],
      ),
      const Divider(height: 4, color: AppColors.tileBorder),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: _SwitchRow(
              title: 'Debug log',
              value: widget.logging,
              onChanged: widget.onLogging,
            ),
          ),
          _CompactButton(
            icon: Icons.ios_share_rounded,
            label: 'SHARE REPORT',
            onPressed: widget.onShare,
          ),
        ],
      ),
    ],
  );
}

const _hintStyle = TextStyle(fontSize: 11.5, height: 1.3, color: Colors.black54);
const _metaStyle = TextStyle(
  fontSize: 11.5,
  fontWeight: FontWeight.w800,
  color: Colors.black54,
);

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkInk,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Transform.scale(
              scale: 0.8,
              alignment: Alignment.centerRight,
              child: Switch(
                value: value,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                activeTrackColor: AppColors.okGreen,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
