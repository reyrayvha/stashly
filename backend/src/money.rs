//! Aritmetika uang integer (ADR-0003). Semua aturan pembulatan: docs/glossary.md#pembulatan.
//! Nominal selalu `i64` Rupiah utuh dan tidak pernah negatif di fungsi-fungsi ini.

/// Pembagian bulat ke atas untuk bilangan non-negatif. `b` harus > 0.
pub fn ceil_div(a: i64, b: i64) -> i64 {
    debug_assert!(a >= 0 && b > 0, "ceil_div({a}, {b})");
    (a + b - 1) / b
}

/// Bulatkan ke atas ke kelipatan `step` (mis. 1_000 atau 100).
pub fn ceil_to(x: i64, step: i64) -> i64 {
    ceil_div(x, step) * step
}

/// Persentase progres integer, dibulatkan ke bawah, maksimal 100.
pub fn percent(collected: i64, target: i64) -> i64 {
    if target <= 0 {
        return 0;
    }
    (collected.max(0).saturating_mul(100) / target).min(100)
}

/// Format teks UI: titik ribuan, tanpa desimal dan tanpa awalan (`1250000` → `1.250.000`).
pub fn format_rupiah(amount: i64) -> String {
    let digits = amount.unsigned_abs().to_string();
    let mut out = String::with_capacity(digits.len() + digits.len() / 3 + 1);
    for (i, c) in digits.chars().enumerate() {
        if i > 0 && (digits.len() - i).is_multiple_of(3) {
            out.push('.');
        }
        out.push(c);
    }
    if amount < 0 {
        out.insert(0, '-');
    }
    out
}

/// Ekuivalen bulanan untuk langganan tahunan.
pub fn monthly_from_yearly(amount: i64) -> i64 {
    ceil_div(amount, 12)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rupiah_uses_dot_thousands_without_decimals() {
        for (n, s) in [
            (0, "0"),
            (999, "999"),
            (1_000, "1.000"),
            (186_000, "186.000"),
            (1_250_000, "1.250.000"),
            (10_000_000_000, "10.000.000.000"),
            (-1_500, "-1.500"),
        ] {
            assert_eq!(format_rupiah(n), s);
        }
    }

    // Baris tabel di docs/glossary.md#pembulatan — bila tabel berubah, test ini ikut berubah.

    #[test]
    fn glossary_daily_simulation_rounds_up_to_thousand() {
        // sisa 4.200.000, 170 hari → 24.706 → 25.000
        assert_eq!(ceil_div(4_200_000, 170), 24_706);
        assert_eq!(ceil_to(ceil_div(4_200_000, 170), 1_000), 25_000);
        // sisa 6.600.000, 132 hari → tepat 50.000, tidak naik
        assert_eq!(ceil_to(ceil_div(6_600_000, 132), 1_000), 50_000);
    }

    #[test]
    fn glossary_family_plan_share_rounds_up_to_hundred() {
        assert_eq!(ceil_to(ceil_div(86_900, 6), 100), 14_500);
        assert_eq!(ceil_to(ceil_div(186_000, 4), 100), 46_500);
        assert_eq!(ceil_to(ceil_div(100_000, 3), 100), 33_400);
    }

    #[test]
    fn glossary_yearly_to_monthly() {
        assert_eq!(monthly_from_yearly(300_000), 25_000);
        assert_eq!(monthly_from_yearly(100), 9);
    }

    #[test]
    fn glossary_percent_floors_and_caps() {
        assert_eq!(percent(7_800_000, 12_000_000), 65);
        assert_eq!(percent(5_400_000, 12_000_000), 45);
        assert_eq!(percent(6_600_000, 10_000_000), 66);
        assert_eq!(percent(15_000_000, 10_000_000), 100);
        assert_eq!(percent(0, 10_000_000), 0);
        assert_eq!(percent(1, 0), 0);
    }

    #[test]
    fn ceil_div_exact_and_zero() {
        assert_eq!(ceil_div(0, 7), 0);
        assert_eq!(ceil_div(14, 7), 2);
        assert_eq!(ceil_div(15, 7), 3);
        assert_eq!(ceil_to(0, 1_000), 0);
    }
}
