import 'package:timezone/data/latest.dart' as data;
import 'package:timezone/timezone.dart' as tz;

/// Keep persisted instants in UTC. Only calendar boundaries and display use Colombo.
abstract final class BusinessTime {
  static final tz.Location _zone = _init();

  static tz.Location _init() {
    data.initializeTimeZones();
    return tz.getLocation('Asia/Colombo');
  }

  static tz.TZDateTime local(DateTime instant) =>
      tz.TZDateTime.from(instant, _zone);

  static tz.TZDateTime now() => local(DateTime.now());

  static ({DateTime start, DateTime end}) dayUtc(DateTime instant) {
    final d = local(instant);
    return (
      start: tz.TZDateTime(_zone, d.year, d.month, d.day).toUtc(),
      end: tz.TZDateTime(_zone, d.year, d.month, d.day + 1).toUtc(),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String date(DateTime instant) {
    final d = local(instant);
    return '${_two(d.day)}/${_two(d.month)}/${d.year}';
  }

  static String time(DateTime instant) {
    final d = local(instant);
    return '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
  }

  static String stamp(DateTime instant) => '${date(instant)}  ${time(instant)}';
}
