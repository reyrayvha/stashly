//! Aturan murni brankas: kode undangan (VLT-001) dan aksen/bentuk anggota berurutan (VLT-023).

use uuid::Uuid;

/// A–Z dan 2–9 tanpa O, 0, I, 1: tepat 32 simbol, jadi 5 bit acak = 1 simbol tanpa bias.
pub const INVITE_ALPHABET: &[u8; 32] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
pub const INVITE_LEN: usize = 6;
/// Batas anggota per brankas (VLT-003).
pub const MAX_MEMBERS: i64 = 12;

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
