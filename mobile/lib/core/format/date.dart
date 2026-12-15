/// Format tanggal untuk tampilan (`16 Des 2026`) dan kontrak API (`YYYY-MM-DD`).
/// Nama bulan Indonesia ditulis di sini, tanpa paket intl (docs/mobile-plan.md).
const _bulan = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des', //
];

String formatDate(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

String toApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _bulanPenuh = [
  'JANUARI',
  'FEBRUARI',
  'MARET',
  'APRIL',
  'MEI',
  'JUNI',
  'JULI',
  'AGUSTUS',
  'SEPTEMBER',
  'OKTOBER',
  'NOVEMBER',
  'DESEMBER', //
];

/// Header bulan: `DESEMBER 2026` (SUB-031).
String formatMonthYear(DateTime d) => '${_bulanPenuh[d.month - 1]} ${d.year}';

/// Periode `2026-12` menjadi `DES 2026` (FAM-020). Format tak dikenal dikembalikan apa adanya.
String formatPeriod(String period) {
  final m = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(period);
  if (m == null) return period;
  return '${_bulan[int.parse(m.group(2)!) - 1].toUpperCase()} ${m.group(1)}';
}

/// Waktu catatan: `12 Des 2026 \u2022 19:40 WIB`. Zona memakai nama zona perangkat bila ada.
String formatDateTime(DateTime d) {
  final hm =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  final zone = d.timeZoneName;
  final label = RegExp(r'^[A-Za-z]{2,5}$').hasMatch(zone) ? ' $zone' : '';
  return '${formatDate(d)} \u2022 $hm$label';
}

/// Tanggal tagih tanpa tahun: `16 Des`, `02 Jan` (SUB-012).
String formatDayMonth(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_bulan[d.month - 1]}';

/// `YYYY-MM-DD` -> tanggal lokal tanpa jam; null bila bukan tanggal yang sah.
DateTime? parseApiDate(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final date = DateTime(y, mo, d);
  return date.year == y && date.month == mo && date.day == d ? date : null;
}

/// Hari ini tanpa jam, di zona perangkat.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
