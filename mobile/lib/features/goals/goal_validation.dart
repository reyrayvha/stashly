import '../../core/format/date.dart';

const goalNameMax = 40;
const goalAmountMin = 1000;
const goalAmountMax = 10000000000;

class GoalFormErrors {
  const GoalFormErrors({this.name, this.amount, this.date});

  final String? name;
  final String? amount;
  final String? date;

  bool get isValid => name == null && amount == null && date == null;
}

/// Validasi klien, sama dengan kontrak (GOAL-001/002): nama 1-40, nominal 1.000-10.000.000.000,
/// tanggal setelah hari ini. Server tetap penentu (zona waktu pengguna, 422 `fields`).
GoalFormErrors validateGoalForm({
  required String name,
  required int? amount,
  required DateTime? date,
  required DateTime today,
}) {
  final n = name.trim();
  return GoalFormErrors(
    name: n.isEmpty
        ? 'Nama target wajib diisi.'
        : (n.runes.length > goalNameMax
              ? 'Nama maksimal $goalNameMax karakter.'
              : null),
    amount: amount == null
        ? 'Nominal wajib diisi.'
        : (amount < goalAmountMin || amount > goalAmountMax
              ? 'Nominal antara Rp 1.000 dan Rp 10.000.000.000.'
              : null),
    date: date == null
        ? 'Tanggal target wajib dipilih.'
        : (!dateOnly(date).isAfter(dateOnly(today))
              ? 'Tanggal target harus setelah hari ini.'
              : null),
  );
}
