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

/// The engine settings a tester is most likely to try. The engine keeps them; this sheet only shows and changes them.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    required this.config,
    required this.onSave,
    required this.onShareReport,
    required this.permissions,
    required this.onOpenPhoneSettings,
    super.key,
  });

  /// What the phone allows right now, and whether that is all the app needs.
  final Future<List<PermissionState>> Function() permissions;
  final Future<void> Function() onOpenPhoneSettings;

  /// The config in effect, from `BgLocation.getConfig()`.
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

  @override
  Widget build(BuildContext context) => Padding(
    // Above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Header(),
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
                      {5.0: '5 m', 10.0: '10 m', 15.0: '15 m', 25.0: '25 m'},
                    ),
                    _choice(
                      Icons.local_parking_rounded,
                      'TRIP ENDS AFTER STANDING STILL',
                      'stopTimeoutMs',
                      {
                        60000: '1 min',
                        120000: '2 min',
                        180000: '3 min',
                        300000: '5 min',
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
                          Icons.directions_walk_rounded,
                          'ACTIVITY RECOGNITION',
                        ),
                        const SizedBox(height: 4),
                        _SwitchRow(
                          title: 'Use the motion sensors',
                          value: _value('enableActivityRecognition') == true,
                          onChanged: (on) =>
                              _set('enableActivityRecognition', on),
                        ),
                        const Text(
                          'Tells walking, cycling and riding apart, and notices sooner that a trip starts.',
                          style: _hintStyle,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _PermissionsCard(
                  permissions: widget.permissions,
                  onOpen: () => _run(widget.onOpenPhoneSettings),
                ),
                const SizedBox(height: 12),
                _ReportCard(
                  logging: _value('debug') == true,
                  onLogging: (on) => _set('debug', on),
                  onShare: () => _run(widget.onShareReport),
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
  const _Header();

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
  );
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 48,
    child: OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.electricBlue,
        side: const BorderSide(color: AppColors.electricBlue, width: 2),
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

class _PermissionsCard extends StatefulWidget {
  const _PermissionsCard({required this.permissions, required this.onOpen});

  final Future<List<PermissionState>> Function() permissions;
  final VoidCallback onOpen;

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
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.darkInk,
            ),
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeTrackColor: AppColors.okGreen,
        ),
      ],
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
