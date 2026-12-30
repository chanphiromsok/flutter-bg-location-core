import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

/// Writes the engine's log as a file that is safe to post in public, and returns it. Null when there is no log yet.
///
/// The raw files must never be posted: `audit.log` holds every position, and `outbox.db` holds positions and login tokens.
Future<File?> writeBetaReport(
  Map<String, Object?> config, {
  String? buildInfo,
}) async {
  final support = (await getApplicationSupportDirectory()).path;
  final folder = Platform.isIOS ? '$support/com.core.bglocation' : support;
  final target = File(
    '${(await getTemporaryDirectory()).path}/bg_location_report.txt',
  );
  final header = reportHeader(config, buildInfo: buildInfo);
  // Up to 10 MB of log, so not on the UI thread.
  final written = await Isolate.run(() async {
    final lines = <String>[];
    // The older part first.
    for (final name in ['audit.log.1', 'audit.log']) {
      final file = File('$folder/$name');
      if (!file.existsSync()) continue;
      lines.addAll(
        await file
            .openRead()
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .toList(),
      );
    }
    final report = cleanLog(lines);
    if (report.isEmpty) return false;
    await target.writeAsString('$header\n${report.join('\n')}\n');
    return true;
  });
  return written ? target : null;
}

/// Settings that say nothing about the person or their server.
String reportHeader(Map<String, Object?> config, {String? buildInfo}) {
  const safe = [
    'desiredAccuracy',
    'locationUpdateIntervalMs',
    'distanceFilter',
    'stationaryRadius',
    'stopTimeoutMs',
    'maxAccuracy',
    'preventSuspend',
    'directGps',
    'keepAwakeOnWifi',
    'preferGpsOverNetwork',
    'enableActivityRecognition',
    'disableStopDetection',
    'stopOnTerminate',
    'heartbeatIntervalMs',
    'batchSync',
  ];
  return [
    'bg_location_core beta report (${Platform.operatingSystem})',
    if (buildInfo != null && buildInfo.isNotEmpty) 'build=$buildInfo',
    'No locations, addresses or tokens. moved_m = metres since the point before.',
    for (final key in safe) '$key=${config[key]}',
    'uploads=${(config['url'] as String? ?? '').isNotEmpty}',
    '',
  ].join('\n');
}

/// Turns log lines into lines without a location.
///
/// Only what is listed here gets through, so a new field in the engine's log stays out until someone adds it. Direction is left out
/// on purpose: with speed and time it would redraw the route.
List<String> cleanLog(Iterable<String> lines) {
  final out = <String>[];
  (double, double)? before;
  for (final line in lines) {
    final Object? entry;
    try {
      entry = jsonDecode(line);
    } on FormatException {
      continue; // cut off in the middle by the rotation
    }
    if (entry is! Map<String, Object?>) continue;
    final event = _word(entry['event']);
    if (event == null) continue;

    final fields = <String>[];
    if (entry case {'lat': final num lat, 'lng': final num lng}) {
      final here = (lat.toDouble(), lng.toDouble());
      if (before != null) fields.add('moved_m=${_metres(before, here)}');
      before = here;
    }
    for (final key in const ['acc', 'spd', 'age_ms', 'mock', 'source']) {
      final value = _word(entry[key]);
      if (value != null) fields.add('$key=$value');
    }
    fields.addAll(_cleanDetail(entry['detail']));

    out.add(
      [
        _time(entry['ts']),
        _word(entry['phase']) ?? '-',
        event,
        ...fields,
      ].join(' '),
    );
  }
  const most = 40000;
  return out.length > most ? out.sublist(out.length - most) : out;
}

const _safeDetails = {
  'acc',
  'ack',
  'age',
  'age_ms',
  'age_s',
  'anchor_age_ms',
  'appState',
  'auth', //
  'availMB', 'available', 'batch', 'batt', 'bg', 'bgRefresh', 'blocked', //
  'chg',
  'coldBg',
  'commit',
  'component',
  'conn',
  'count',
  'delay',
  'delayMs',
  'device',
  'disp', //
  'distM', 'durMs', 'early_ms', 'exactAlarms', 'fix_acc', 'followUpMs', //
  'from', 'gms', 'intMs', 'interval', 'kind', 'late_m', 'launchFlag', 'left', //
  'life', 'lpm', 'memMB', 'minDist', 'mode', 'motion', 'moved_m', 'next_s', //
  'parked_s', 'passiveSuspend', 'phase', 'prevExit', 'prio', 'purpose', //
  'rearm', 'reason', 'reducedAcc', 'relaunch', 'remaining', 'resume_moving', //
  'retryable', 'scr', 'sdk', 'seed_age_ms', 'signal', 'silent_s', //
  'since_start_ms', 'spd', 'src', 'status', 'thermal', 'timedOut', 'to', //
  'trigger', //
};

Iterable<String> _cleanDetail(Object? detail) sync* {
  if (detail is! String) return;
  // One plain word, such as "stopCheck" or "STILL->IN_VEHICLE". Letters only: nothing here can be a coordinate.
  if (RegExp(r'^[A-Za-z_]+((->|:)[A-Za-z_]+)?$').hasMatch(detail)) {
    yield detail;
    return;
  }
  for (final part in detail.split(',')) {
    final at = part.indexOf('=');
    if (at < 0) continue;
    final key = part.substring(0, at).trim();
    final value = _word(part.substring(at + 1).trim());
    if (_safeDetails.contains(key) && value != null) yield '$key=$value';
  }
}

/// A number, a flag or one short word. Addresses, JSON and sentences are not.
///
/// Never more than 2 decimals, so even a coordinate under a wrong name would only be good to about a kilometre.
String? _word(Object? value) {
  if (value is bool) return '$value';
  final text = '$value';
  final number = value is num || value is String ? double.tryParse(text) : null;
  if (number != null) {
    return text.contains(RegExp(r'\.\d{3}|e', caseSensitive: false))
        ? number.toStringAsFixed(2)
        : text;
  }
  if (value is! String) return null;
  return RegExp(r'^[A-Za-z0-9_.+-]{1,40}$').hasMatch(value) ? value : null;
}

/// "12-24 14:21:02", without the year or the time zone, which would tell the region.
String _time(Object? ts) => ts is String && ts.length >= 19 && ts[10] == 'T'
    ? ts.substring(5, 19).replaceFirst('T', ' ')
    : '-';

int _metres((double, double) a, (double, double) b) {
  const rad = pi / 180;
  final h =
      pow(sin((b.$1 - a.$1) * rad / 2), 2) +
      cos(a.$1 * rad) * cos(b.$1 * rad) * pow(sin((b.$2 - a.$2) * rad / 2), 2);
  return (2 * 6371000 * asin(min(1, sqrt(h)))).round();
}
