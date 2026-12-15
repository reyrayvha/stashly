import '../../core/format/date.dart';

const vaultNameMax = 40;
const vaultTargetMin = 10000;
const vaultTargetMax = 10000000000;
const vaultEntryMin = 1;
const vaultEntryMax = 1000000000;
const vaultNoteMax = 80;

class VaultFormErrors {
  const VaultFormErrors({this.name, this.target, this.date});

  final String? name;
  final String? target;
  final String? date;

  bool get isValid => name == null && target == null && date == null;
}

/// Validasi form brankas (VLT-001): nama 1-40, target Rp 10.000-10.000.000.000, tanggal setelah hari ini.
VaultFormErrors validateVaultForm({
  required String name,
  required int? target,
  required DateTime? date,
  required DateTime today,
}) {
  final n = name.trim();
  return VaultFormErrors(
    name: n.isEmpty
        ? 'Nama brankas wajib diisi.'
        : (n.runes.length > vaultNameMax
              ? 'Nama maksimal $vaultNameMax karakter.'
              : null),
    target: target == null
        ? 'Target wajib diisi.'
        : (target < vaultTargetMin || target > vaultTargetMax
              ? 'Target antara Rp 10.000 dan Rp 10.000.000.000.'
              : null),
    date: date == null
        ? 'Tanggal target wajib dipilih.'
        : (!dateOnly(date).isAfter(dateOnly(today))
              ? 'Tanggal target harus setelah hari ini.'
              : null),
  );
}

/// Kode undangan sah: 6 karakter A-Z dan 2-9 tanpa O/0/I/1 (VLT-001).
bool isValidInviteCode(String code) =>
    RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(code);

/// Teks bagikan undangan: kode dan tautan `https://stashly.id/j/{code}` (VLT-004).
String inviteShareText(String vaultName, String code) =>
    'Gabung brankas "$vaultName" di Stashly.\nKode undangan: $code\nhttps://stashly.id/j/$code';

/// Pesan galat setoran (VLT-010): Rp 1 sampai Rp 1.000.000.000; catatan <= 80 karakter.
({String? amount, String? note}) validateVaultEntry(int? amount, String note) =>
    (
      amount: amount == null || amount < vaultEntryMin || amount > vaultEntryMax
          ? 'Nominal antara Rp 1 dan Rp 1.000.000.000.'
          : null,
      note: note.trim().runes.length > vaultNoteMax
          ? 'Catatan maksimal $vaultNoteMax karakter.'
          : null,
    );
