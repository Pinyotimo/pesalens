/// Nairobi Securities Exchange hours: weekdays 09:00–15:00 EAT (UTC+3).
bool isMarketOpen([DateTime? now]) {
  final eat = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 3));
  if (eat.weekday >= DateTime.saturday) return false; // Sat + Sun
  final minutes = eat.hour * 60 + eat.minute;
  return minutes >= 9 * 60 && minutes < 15 * 60;
}

String marketStatusText([DateTime? now]) =>
    isMarketOpen(now) ? 'Open · 9:00 AM – 3:00 PM EAT' : 'Closed';
