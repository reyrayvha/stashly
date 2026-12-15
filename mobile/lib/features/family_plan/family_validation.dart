const planNameMax = 40;
const planPriceMin = 1000;
const planPriceMax = 10000000;
const planSlotsMin = 2;
const planSlotsMax = 10;
const memberNameMax = 24;

class PlanFormErrors {
  const PlanFormErrors({this.name, this.price});

  final String? name;
  final String? price;

  bool get isValid => name == null && price == null;
}

/// Validasi form plan (FAM-001): nama 1-40, harga Rp 1.000-10.000.000. Harga tidak diperiksa bila plan
/// tertaut ke langganan ([priceFromSubscription]): server mengisinya dari ekuivalen bulanan (FAM-002).
PlanFormErrors validatePlanForm({
  required String name,
  required int? price,
  required bool priceFromSubscription,
}) {
  final n = name.trim();
  return PlanFormErrors(
    name: n.isEmpty
        ? 'Nama plan wajib diisi.'
        : (n.runes.length > planNameMax
              ? 'Nama maksimal $planNameMax karakter.'
              : null),
    price: priceFromSubscription
        ? null
        : (price == null
              ? 'Harga wajib diisi.'
              : (price < planPriceMin || price > planPriceMax
                    ? 'Harga antara Rp 1.000 dan Rp 10.000.000.'
                    : null)),
  );
}

/// Nama anggota 1-24 karakter (FAM-004). Mengembalikan pesan galat atau null.
String? validateMemberName(String raw) {
  final n = raw.trim();
  if (n.isEmpty) {
    return 'Nama wajib diisi.';
  }
  if (n.runes.length > memberNameMax) {
    return 'Nama maksimal $memberNameMax karakter.';
  }
  return null;
}
