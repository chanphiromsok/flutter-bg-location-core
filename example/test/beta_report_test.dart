import 'package:bg_location_example/features/settings/beta_report.dart';
import 'package:flutter_test/flutter_test.dart';

String _raw(double lat, double lng) =>
    '{"ts":"2026-01-02T03:04:05.678+0700","ms":1,"event":"raw_location","phase":"MOVING","source":"stream",'
    '"provider":"corelocation","lat":$lat,"lng":$lng,"acc":5.5,"spd":12.0,"brg":91.5,"alt":7.0,"age_ms":10,"mock":false}';

String _line(String event, String detail) =>
    '{"ts":"2026-01-02T03:04:05.678+0700","event":"$event","phase":"MOVING","detail":"$detail"}';

void main() {
  test('a position becomes the metres since the one before', () {
    final report = cleanLog([_raw(51.5074, -0.1278), _raw(51.5084, -0.1278)]);
    expect(report, [
      '01-02 03:04:05 MOVING raw_location acc=5.5 spd=12.0 age_ms=10 mock=false source=stream',
      '01-02 03:04:05 MOVING raw_location moved_m=111 acc=5.5 spd=12.0 age_ms=10 mock=false source=stream',
    ]);
  });

  test('positions, ids, addresses and free text in a detail are dropped', () {
    final report = cleanLog([
      _line(
        'fix_accepted',
        'uuid=AB-1,lat=51.5074,lng=-0.1278,acc=5.0,spd=12.0',
      ),
      _line('geofence_exit', 'EXIT 51.5074,-0.1278'),
      _line('error', 'component=sync,msg=no route to example.com'),
      _line(
        'config_updated',
        r'{\"url\":\"https://example.com\",\"accessToken\":\"secret\"}',
      ),
      _line('something_new', 'where=51.5074,home=yes'),
    ]);
    expect(report.map((l) => l.substring('01-02 03:04:05 MOVING '.length)), [
      'fix_accepted acc=5.0 spd=12.0',
      'geofence_exit',
      'error component=sync',
      'config_updated',
      'something_new',
    ]);
  });

  test('what helps to find a bug is kept', () {
    final report = cleanLog([
      _line('state_change', 'from=MOVING,to=STATIONARY,batt=0.82,chg=false'),
      _line('timer_fired', 'stopCheck'),
      _line('activity_change', 'STILL->IN_VEHICLE'),
    ]);
    expect(report.map((l) => l.substring('01-02 03:04:05 MOVING '.length)), [
      'state_change from=MOVING to=STATIONARY batt=0.82 chg=false',
      'timer_fired stopCheck',
      'activity_change STILL->IN_VEHICLE',
    ]);
  });

  test('no number has more than 2 decimals', () {
    final report = cleanLog([
      _line('fix_dropped', 'reason=poor,acc=51.507412,spd=1.5E-4,age_ms=12'),
    ]);
    expect(report.single, endsWith('reason=poor acc=51.51 spd=0.00 age_ms=12'));
  });

  test('broken lines are skipped', () {
    expect(cleanLog(['', '{"event":"raw_loc', '[1]', '{}']), isEmpty);
  });

  test('the header names no server', () {
    final header = reportHeader({
      'desiredAccuracy': 'high',
      'url': 'https://example.com/x',
      'accessToken': 'secret',
      'headers': {'X-Key': 'secret'},
    });
    expect(header, contains('desiredAccuracy=high'));
    expect(header, contains('uploads=true'));
    expect(header, isNot(contains('example.com')));
    expect(header, isNot(contains('secret')));
  });
}
