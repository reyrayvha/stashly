//! Aturan murni brankas: kode undangan (VLT-001) dan aksen/bentuk anggota berurutan (VLT-023).

use std::collections::BTreeMap;

use chrono::NaiveDate;
use uuid::Uuid;

/// A–Z dan 2–9 tanpa O, 0, I, 1: tepat 32 simbol, jadi 5 bit acak = 1 simbol tanpa bias.
pub const INVITE_ALPHABET: &[u8; 32] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
pub const INVITE_LEN: usize = 6;
/// Batas anggota per brankas (VLT-003).
pub const MAX_MEMBERS: i64 = 12;

pub const NAME_MAX: usize = 40;
pub const TARGET_MIN: i64 = 10_000;
pub const TARGET_MAX: i64 = 10_000_000_000;

pub type FieldErrors = BTreeMap<String, String>;

/// VLT-001: nama 1–40 karakter (setelah di-trim), target Rp 10.000 – Rp 10.000.000.000, tanggal
/// target setelah hari ini (zona pengguna). Semua kesalahan dikumpulkan sekaligus.
pub fn validate_vault(
    name: Option<String>,
    target_amount: Option<i64>,
    target_date: Option<NaiveDate>,
    today: NaiveDate,
) -> Result<(String, i64, NaiveDate), FieldErrors> {
    let mut e = FieldErrors::new();
    let missing = "Wajib diisi.".to_string();
    let name = match name.map(|n| n.trim().to_string()) {
        None => {
            e.insert("name".into(), missing.clone());
            None
        }
        Some(n) if n.is_empty() => {
            e.insert("name".into(), "Nama tidak boleh kosong.".into());
            None
        }
        Some(n) if n.chars().count() > NAME_MAX => {
            e.insert("name".into(), format!("Nama maksimal {NAME_MAX} karakter."));
            None
        }
        Some(n) => Some(n),
    };
    let amount = match target_amount {
        None => {
            e.insert("target_amount".into(), missing.clone());
            None
        }
        Some(a) if !(TARGET_MIN..=TARGET_MAX).contains(&a) => {
            e.insert(
                "target_amount".into(),
                "Target harus antara Rp 10.000 dan Rp 10.000.000.000.".into(),
            );
            None
        }
        Some(a) => Some(a),
    };
    let date = match target_date {
        None => {
            e.insert("target_date".into(), missing);
            None
        }
        Some(d) if d <= today => {
            e.insert(
                "target_date".into(),
                "Tanggal target harus setelah hari ini.".into(),
            );
            None
        }
        Some(d) => Some(d),
    };
    match (name, amount, date) {
        (Some(n), Some(a), Some(d)) if e.is_empty() => Ok((n, a, d)),
        _ => Err(e),
    }
}

/// VLT-010: nominal Rp 1 – Rp 1.000.000.000 dan catatan opsional ≤ 80 karakter (di-trim; kosong
/// dianggap tidak ada). Semua kesalahan dikumpulkan sekaligus.
pub fn validate_deposit(
    amount: Option<i64>,
    note: Option<String>,
) -> Result<(i64, Option<String>), FieldErrors> {
    use crate::goals::service::{ENTRY_MAX, ENTRY_MIN, NOTE_MAX};
    let mut e = FieldErrors::new();
    match amount {
        None => {
            e.insert("amount".into(), "Wajib diisi.".into());
        }
        Some(a) if !(ENTRY_MIN..=ENTRY_MAX).contains(&a) => {
            e.insert(
                "amount".into(),
                "Nominal harus antara Rp 1 dan Rp 1.000.000.000.".into(),
            );
        }
        Some(_) => {}
    }
    let note = note.map(|n| n.trim().to_string()).filter(|n| !n.is_empty());
    if note.as_ref().is_some_and(|n| n.chars().count() > NOTE_MAX) {
        e.insert(
            "note".into(),
            format!("Catatan maksimal {NOTE_MAX} karakter."),
        );
    }
    match amount {
        Some(a) if e.is_empty() => Ok((a, note)),
        _ => Err(e),
    }
}

/// Kode undangan acak. Sumber acaknya enam byte terakhir UUID v7 (diambil dari CSPRNG OS), jadi
/// tidak perlu crate `rand`. Keunikan dijamin UNIQUE di DB; pemanggil mengulang bila bentrok
/// (maksimal 5 kali, lihat design.md).
pub fn generate_invite_code() -> String {
    let id = Uuid::now_v7();
    id.as_bytes()[10..16]
        .iter()
        .map(|b| INVITE_ALPHABET[(*b & 31) as usize] as char)
        .collect()
}

/// Bentuk kode yang sah: 6 simbol dari alfabet di atas. Dipakai untuk menolak masukan sampah
/// sebelum menyentuh DB (hasilnya tetap `INVITE_NOT_FOUND`).
pub fn is_valid_invite_code(code: &str) -> bool {
    code.len() == INVITE_LEN && code.bytes().all(|b| INVITE_ALPHABET.contains(&b))
}

/// Urutan aksen+bentuk saat bergabung (VLT-023): biru-lingkaran, merah-persegi,
/// kuning-segitiga, hitam-lingkaran, lalu berulang.
const MEMBER_STYLES: [(&str, &str); 4] = [
    ("blue", "circle"),
    ("red", "square"),
    ("yellow", "triangle"),
    ("black", "circle"),
];

/// Gaya anggota ke-`ordinal` (mulai 0: pembuat/owner).
pub fn member_style(ordinal: i64) -> (&'static str, &'static str) {
    MEMBER_STYLES[ordinal.rem_euclid(MEMBER_STYLES.len() as i64) as usize]
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::style::{valid_accent, valid_shape};

    fn d(y: i32, m: u32, day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(y, m, day).unwrap()
    }

    #[test]
    fn vlt_010_deposit_amount_and_note_rules() {
        assert_eq!(validate_deposit(Some(1), None), Ok((1, None)));
        assert_eq!(
            validate_deposit(Some(1_000_000_000), Some("  kas  ".into())),
            Ok((1_000_000_000, Some("kas".into())))
        );
        assert_eq!(validate_deposit(Some(5), Some("   ".into())), Ok((5, None)));
        assert!(validate_deposit(Some(5), Some("x".repeat(80))).is_ok());
        for bad in [0, -5, 1_000_000_001] {
            assert!(
                validate_deposit(Some(bad), None)
                    .unwrap_err()
                    .contains_key("amount"),
                "{bad}"
            );
        }
        let e = validate_deposit(None, Some("x".repeat(81))).unwrap_err();
        assert_eq!(
            e.keys().map(String::as_str).collect::<Vec<_>>(),
            ["amount", "note"]
        );
    }

    #[test]
    fn vlt_001_valid_input_is_trimmed_and_accepted() {
        let ok = validate_vault(
            Some("  Liburan Bali ".into()),
            Some(10_000),
            Some(d(2027, 1, 1)),
            d(2026, 12, 31),
        );
        assert_eq!(ok, Ok(("Liburan Bali".into(), 10_000, d(2027, 1, 1))));
        assert!(
            validate_vault(
                Some("x".repeat(40)),
                Some(TARGET_MAX),
                Some(d(2027, 1, 1)),
                d(2026, 12, 31)
            )
            .is_ok()
        );
    }

    #[test]
    fn vlt_001_rejects_each_bad_field_and_reports_all_at_once() {
        let today = d(2026, 12, 31);
        let e = validate_vault(Some("  ".into()), Some(9_999), Some(today), today).unwrap_err();
        assert_eq!(
            e.keys().map(String::as_str).collect::<Vec<_>>(),
            ["name", "target_amount", "target_date"]
        );
        let e = validate_vault(
            Some("x".repeat(41)),
            Some(TARGET_MAX + 1),
            Some(d(2027, 1, 1)),
            today,
        )
        .unwrap_err();
        assert_eq!(
            e.keys().map(String::as_str).collect::<Vec<_>>(),
            ["name", "target_amount"]
        );
        let e = validate_vault(None, None, None, today).unwrap_err();
        assert_eq!(e.len(), 3);
    }

    #[test]
    fn vlt_001_invite_code_is_six_symbols_from_the_restricted_alphabet() {
        for _ in 0..2_000 {
            let c = generate_invite_code();
            assert_eq!(c.len(), 6);
            assert!(is_valid_invite_code(&c), "{c}");
            assert!(!c.contains(['O', '0', 'I', '1']), "{c}");
        }
    }

    #[test]
    fn vlt_001_invite_code_uses_every_symbol_and_is_not_constant() {
        let mut seen = std::collections::HashSet::new();
        let mut codes = std::collections::HashSet::new();
        for _ in 0..3_000 {
            let c = generate_invite_code();
            seen.extend(c.chars());
            codes.insert(c);
        }
        assert_eq!(seen.len(), 32, "semua 32 simbol harus bisa muncul");
        assert!(
            codes.len() > 2_990,
            "kode hampir selalu berbeda: {}",
            codes.len()
        );
    }

    #[test]
    fn vlt_001_alphabet_matches_the_database_constraint() {
        // CHECK di migrasi: ^[A-HJ-NP-Z2-9]{6}$ — A–H, J–N, P–Z, 2–9
        let allowed = |b: u8| matches!(b, b'A'..=b'H' | b'J'..=b'N' | b'P'..=b'Z' | b'2'..=b'9');
        assert!(INVITE_ALPHABET.iter().all(|b| allowed(*b)));
        assert_eq!(
            INVITE_ALPHABET
                .iter()
                .collect::<std::collections::HashSet<_>>()
                .len(),
            32
        );
    }

    #[test]
    fn vlt_001_rejects_malformed_codes() {
        for bad in [
            "", "ABCDE", "ABCDEFG", "abcdef", "ABCDE0", "ABCDEO", "ABCDE1", "ABCDEI", "ABC DE",
            "ABCDÉ2",
        ] {
            assert!(!is_valid_invite_code(bad), "{bad:?}");
        }
        assert!(is_valid_invite_code("K7M2QX"));
    }

    #[test]
    fn vlt_023_members_get_style_in_the_specified_order_then_repeat() {
        let got: Vec<_> = (0..8).map(member_style).collect();
        assert_eq!(
            got,
            [
                ("blue", "circle"),
                ("red", "square"),
                ("yellow", "triangle"),
                ("black", "circle"),
                ("blue", "circle"),
                ("red", "square"),
                ("yellow", "triangle"),
                ("black", "circle"),
            ]
        );
    }

    #[test]
    fn vlt_023_styles_are_valid_for_the_database_constraint() {
        for i in 0..12 {
            let (a, s) = member_style(i);
            assert!(valid_accent(a) && valid_shape(s));
        }
    }
}
