String _two(int n) => n.toString().padLeft(2, '0');

/// 3725 s → "1:02:05", 125 s → "2:05".
String formatPosition(Duration d) {
  final seconds = d.isNegative ? 0 : d.inSeconds;
  final h = seconds ~/ 3600;
  final m = (seconds ~/ 60) % 60;
  final s = seconds % 60;
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '$m:${_two(s)}';
}

/// 6130 s → "1 sa 42 dk".
String? formatRuntime(Duration? d) {
  if (d == null || d.inSeconds == 0) return null;
  final minutes = (d.inSeconds / 60).round();
  return minutes >= 60
      ? '${minutes ~/ 60} sa ${minutes % 60} dk'
      : '$minutes dk';
}

String formatClock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

const _months = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık', //
];

String formatDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

/// First four-digit year in a panel's free-form date.
String? yearOf(String? date) =>
    date == null ? null : RegExp(r'\d{4}').firstMatch(date)?[0];
