import '../../core/format/date.dart';

const subNameMax = 40;
const subAmountMin = 1000;
const subAmountMax = 100000000;
const subLabelMax = 24;

class SubscriptionFormErrors {
  const SubscriptionFormErrors({this.name, this.amount, this.date, this.label});

  final String? name;
  final String? amount;
  final String? date;
  final String? label;

  bool get isValid =>
      name == null && amount == null && date == null && label == null;
}

/// Label metode bayar ditolak bila memuat >= 8 digit berurutan; spasi, tanda hubung, dan titik di antara
/// angka tidak memutus deret (SUB-002). Sama dengan server, supaya nomor kartu tidak sempat terkirim.
bool looksLikeCardNumber(String label) =>
    RegExp(r'\d{8,}').hasMatch(label.replaceAll(RegExp(r'[ \-.]'), ''));

/// Validasi klien sama dengan kontrak (SUB-001, 002): nama 1-40, nominal 1.000-100.000.000, tanggal tagih
/// tidak sebelum hari ini (hari ini boleh), label <= 24 dan bukan nomor kartu. Server tetap penentu.
SubscriptionFormErrors validateSubscriptionForm({
  required String name,
  required int? amount,
  required DateTime? date,
  required String label,
  required DateTime today,
  bool checkDate = true,
}) {
  final n = name.trim();
  final l = label.trim();
  return SubscriptionFormErrors(
    name: n.isEmpty
        ? 'Nama langganan wajib diisi.'
        : (n.runes.length > subNameMax
              ? 'Nama maksimal $subNameMax karakter.'
              : null),
    amount: amount == null
        ? 'Nominal wajib diisi.'
        : (amount < subAmountMin || amount > subAmountMax
              ? 'Nominal antara Rp 1.000 dan Rp 100.000.000.'
              : null),
    date: !checkDate
        ? null
        : (date == null
              ? 'Tanggal tagih wajib dipilih.'
              : (dateOnly(date).isBefore(dateOnly(today))
                    ? 'Tanggal tagih tidak boleh sebelum hari ini.'
                    : null)),
    label: l.runes.length > subLabelMax
        ? 'Label maksimal $subLabelMax karakter.'
        : (looksLikeCardNumber(l)
              ? 'Jangan masukkan nomor kartu atau rekening. Cukup nama metodenya, mis. "Gopay Auto".'
              : null),
  );
}
