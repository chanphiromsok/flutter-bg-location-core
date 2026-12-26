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
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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

  /// Shows Android-only engine switches (`enableSignificantMotion`, `directGps`).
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
    IconData icon,
    String title,
    String key,
    Map<T, String> options,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Label(icon, title),
      const SizedBox(height: 8),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Card(
                  children: [
                    _choice(
                      Icons.gps_fixed_rounded,
                      'ACCURACY',
                      'desiredAccuracy',
                      {'high': 'High', 'medium': 'Medium', 'low': 'Low'},
                    ),
                    _choice(
                      Icons.timer_outlined,
                      'A POINT AT MOST EVERY',
                      'locationUpdateIntervalMs',
                      {1000: '1 s', 5000: '5 s', 10000: '10 s', 30000: '30 s'},
                    ),
                    _choice(
                      Icons.straighten_rounded,
                      'AND AFTER MOVING',
                      'distanceFilter',
                      {
                        5.0: '5 m',
                        10.0: '10 m',
                        15.0: '15 m',
                        30.0: '30 m',
                        50.0: '50 m',
                      },
                    ),
                    _choice(
                      Icons.radar_rounded,
                      'STATIONARY RADIUS',
                      'stationaryRadius',
                      {
                        30.0: '30 m',
                        50.0: '50 m',
                        100.0: '100 m',
                        150.0: '150 m',
                        200.0: '200 m',
                      },
                    ),
                    _choice(
                      Icons.local_parking_rounded,
                      'TRIP ENDS AFTER STANDING STILL',
                      'stopTimeoutMs',
                      {
                        30000: '30 s',
                        60000: '1 min',
                        180000: '3 min',
                        300000: '5 min',
                      },
                    ),
                    _choice(
                      Icons.filter_center_focus_rounded,
                      'MAX ACCURACY FILTER',
                      'maxAccuracy',
                      {
                        30.0: '30 m',
                        50.0: '50 m',
                        100.0: '100 m',
                        150.0: '150 m',
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _Card(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _Label(
                          Icons.cloud_upload_outlined,
                          'UPLOAD ADDRESS',
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _url,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                          onChanged: (text) => _set('url', text.trim()),
                          decoration: const InputDecoration(
                            hintText: 'https://example.com/locations',
                            helperText: 'Empty: the points stay on this phone.',
                            hintStyle: TextStyle(
                              color: Colors.black38,
                              fontWeight: FontWeight.w500,
                            ),
                            filled: true,
                            fillColor: AppColors.tileFill,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(14),
                              ),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _Card(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _Label(
                          Icons.tune_rounded,
                          'ENGINE BEHAVIOR',
                        ),
                        const SizedBox(height: 4),
                        _SwitchRow(
                          title: 'Activity recognition',
                          subtitle:
                              'Tells walking, cycling and riding apart, and notices sooner that a trip starts.',
                          value: _value('enableActivityRecognition') == true,
                          onChanged: (on) =>
                              _set('enableActivityRecognition', on),
                        ),
                        if (widget.isAndroid) ...[
                          const Divider(height: 16),
                          _SwitchRow(
                            title: 'Significant motion (sns_smd)',
                            subtitle:
                                'Hardware motion sensor wakeup from Doze while parked.',
                            value: _value('enableSignificantMotion') != false,
                            onChanged: (on) =>
                                _set('enableSignificantMotion', on),
                          ),
                          const Divider(height: 16),
                          _SwitchRow(
                            title: 'Direct GPS (high-accuracy trips)',
                            subtitle:
                                'Read the GPS chip directly on 1–10 s high-accuracy trips.',
                            value: _value('directGps') == true,
                            onChanged: (on) => _set('directGps', on),
                          ),
                        ],
                        const Divider(height: 16),
                        _SwitchRow(
                          title: 'Prevent suspend',
                          subtitle:
                              'Keep low-power stationary wakeups active instead of passive sleep.',
                          value: _value('preventSuspend') != false,
                          onChanged: (on) => _set('preventSuspend', on),
                        ),
                        const Divider(height: 16),
                        _SwitchRow(
                          title: 'Disable stop detection',
                          subtitle:
                              'Stay in moving mode continuously without parking.',
                          value: _value('disableStopDetection') == true,
                          onChanged: (on) => _set('disableStopDetection', on),
                        ),
                        const Divider(height: 16),
                        _SwitchRow(
                          title: 'Stop on terminate',
                          subtitle:
                              'Stop tracking if the app is swiped away or killed.',
                          value: _value('stopOnTerminate') == true,
                          onChanged: (on) => _set('stopOnTerminate', on),
                        ),
                      ],
                    ),
                  ],
                ),
                if (widget.onUploadNow != null ||
                    widget.onClearLocations != null) ...[
                  const SizedBox(height: 12),
                  _TrailDataCard(
                    storedCount: widget.storedCount,
                    onUploadNow: widget.onUploadNow == null
                        ? null
                        : () => _run(widget.onUploadNow!),
                    onClearLocations: widget.onClearLocations == null
                        ? null
                        : _confirmClear,
                  ),
                ],
                const SizedBox(height: 12),
                _PermissionsCard(
                  permissions: widget.permissions,
                  onOpen: () => _run(widget.onOpenPhoneSettings),
                  oemBattery: widget.oemBattery,
                  onOpenOemBattery: widget.oemBattery == null
                      ? null
                      : () => _run(widget.oemBattery!.onOpen),
                ),
                const SizedBox(height: 12),
                _ReportCard(
                  logging: _value('debug') == true,
                  onLogging: (on) => _set('debug', on),
                  onShare: () => _run(widget.onShareReport),
                ),
                if (widget.buildInfo case final info?) ...[
                  const SizedBox(height: 12),
                  _Card(
                    children: [
                      const _Label(Icons.commit_rounded, 'ENGINE BUILD'),
                      const SizedBox(height: 6),
                      SelectableText(
                        '${info.version} (${info.commit})',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.darkInk,
                        ),
                      ),
                      if (info.commitMessage.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        SelectableText(
                          info.commitMessage,
                          style: _hintStyle,
                        ),
                      ],
                    ],
                  ),
                ],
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
    padding: const EdgeInsets.fromLTRB(20, 16, 10, 8),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'Settings',
            style: TextStyle(
              fontSize: 24,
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('Reset'),
          ),
          const SizedBox(width: 8),
        ],
        IconButton(
          onPressed: () => Navigator.pop(context),
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded, color: AppColors.darkInk),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.tileFill,
            fixedSize: const Size.square(44),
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
      border: Border(top: BorderSide(color: AppColors.tileBorder, width: 1.5)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  error,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.hotCoral,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            SizedBox(
              height: 56,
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
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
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
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.all(Radius.circular(20)),
      border: Border.fromBorderSide(
        BorderSide(color: AppColors.tileBorder, width: 1.5),
      ),
      boxShadow: [BoxShadow(color: Color(0x12000000), offset: Offset(0, 3))],
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: children,
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16, color: AppColors.electricBlue),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.8,
            color: Colors.black54,
          ),
        ),
      ),
    ],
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
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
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
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          boxShadow: on
              ? const [
                  BoxShadow(color: Color(0x33000000), offset: Offset(0, 2)),
                ]
              : null,
        ),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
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

class _CardButton extends StatelessWidget {
  const _CardButton({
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
    width: double.infinity,
    height: 48,
    child: OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color, width: 2),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      ),
    ),
  );
}

class _TrailDataCard extends StatelessWidget {
  const _TrailDataCard({
    required this.storedCount,
    required this.onUploadNow,
    required this.onClearLocations,
  });

  final int? storedCount;
  final VoidCallback? onUploadNow;
  final VoidCallback? onClearLocations;

  @override
  Widget build(BuildContext context) => _Card(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const _Label(Icons.storage_rounded, 'TRAIL & DATA'),
          if (storedCount case final count?)
            Text(
              count == 1
                  ? '1 recorded point stored on this phone.'
                  : '$count recorded points stored on this phone.',
              style: _hintStyle,
            ),
          if (onUploadNow case final onUploadNow?)
            _CardButton(
              icon: Icons.cloud_upload_rounded,
              label: 'UPLOAD NOW',
              onPressed: onUploadNow,
            ),
          if (onClearLocations case final onClearLocations?)
            _CardButton(
              icon: Icons.delete_outline_rounded,
              label: 'CLEAR STORED LOCATIONS',
              color: AppColors.hotCoral,
              onPressed: onClearLocations,
            ),
        ],
      ),
    ],
  );
}

class _PermissionsCard extends StatefulWidget {
  const _PermissionsCard({
    required this.permissions,
    required this.onOpen,
    this.oemBattery,
    this.onOpenOemBattery,
  });

  final Future<List<PermissionState>> Function() permissions;
  final VoidCallback onOpen;
  final OemBatteryGuide? oemBattery;
  final VoidCallback? onOpenOemBattery;

  @override
  State<_PermissionsCard> createState() => _PermissionsCardState();
}

class _PermissionsCardState extends State<_PermissionsCard> {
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
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const _Label(Icons.lock_open_rounded, 'PERMISSIONS'),
          for (final state in _states)
            Row(
              children: [
                Expanded(
                  child: Text(
                    state.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkInk,
                    ),
                  ),
                ),
                Text(
                  state.value,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: state.enough
                        ? AppColors.okGreen
                        : AppColors.hotCoral,
                  ),
                ),
              ],
            ),
          _CardButton(
            icon: Icons.settings_rounded,
            label: 'OPEN PHONE SETTINGS',
            onPressed: widget.onOpen,
          ),
          if (widget.oemBattery case final oem?) ...[
            if (oem.instructions.isNotEmpty)
              Text(oem.instructions, style: _hintStyle),
            _CardButton(
              icon: Icons.battery_saver_rounded,
              label: 'BATTERY & AUTOSTART',
              onPressed: widget.onOpenOemBattery!,
            ),
          ],
        ],
      ),
    ],
  );
}

const _hintStyle = TextStyle(fontSize: 13, height: 1.35, color: Colors.black54);

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkInk,
                  ),
                ),
                if (subtitle case final subtitle?) ...[
                  const SizedBox(height: 2),
                  Text(subtitle, style: _hintStyle),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.okGreen,
          ),
        ],
      ),
    ),
  );
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.logging,
    required this.onLogging,
    required this.onShare,
  });

  final bool logging;
  final ValueChanged<bool> onLogging;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) => _Card(
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Label(Icons.bug_report_outlined, 'BETA REPORT'),
          const SizedBox(height: 4),
          _SwitchRow(
            title: 'Keep a log on this phone',
            value: logging,
            onChanged: onLogging,
          ),
          const Text(
            'The report is made from this log, without any location, address or token. You can read it before you attach it on '
            'GitHub.',
            style: _hintStyle,
          ),
          const SizedBox(height: 12),
          _CardButton(
            icon: Icons.ios_share_rounded,
            label: 'SHARE REPORT',
            onPressed: onShare,
          ),
        ],
      ),
    ],
  );
}
