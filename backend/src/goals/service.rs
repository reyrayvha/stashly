//! Logika murni target tabungan (tanpa I/O): simulasi, nilai turunan, dan validasi input.
//! Aturan pembulatan: docs/glossary.md#pembulatan. GOAL-001, 002, 004, 020–023, 031.

use std::collections::BTreeMap;

use chrono::NaiveDate;
use serde::Serialize;
use utoipa::ToSchema;

use crate::{
    money::{ceil_div, ceil_to, percent},
    style::{valid_accent, valid_shape},
    time::days_left_inclusive,
};

pub const NAME_MAX: usize = 40;
pub const AMOUNT_MIN: i64 = 1_000;
pub const AMOUNT_MAX: i64 = 10_000_000_000;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, ToSchema)]
#[serde(rename_all = "snake_case")]
pub enum SimState {
    OnTrack,
    Reached,
    Overdue,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, ToSchema)]
pub struct Simulation {
    pub state: SimState,
    /// 0 bila bukan `on_track`.
    pub daily: i64,
    pub weekly: i64,
}

/// Semua nilai turunan satu target pada tanggal `today` (zona pengguna).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Derived {
    pub remaining: i64,
    pub percent: i64,
    pub days_left: i64,
    pub simulation: Simulation,
}

/// GOAL-020..023. `reached` didahulukan dari `overdue`: target yang sudah tercapai tidak pernah "lewat".
pub fn simulate(target: i64, saved: i64, today: NaiveDate, target_date: NaiveDate) -> Simulation {
    let remaining = (target - saved).max(0);
    let days_left = days_left_inclusive(today, target_date);
    let (state, daily) = if remaining == 0 {
        (SimState::Reached, 0)
    } else if days_left < 1 {
        (SimState::Overdue, 0)
    } else {
        (
            SimState::OnTrack,
            ceil_to(ceil_div(remaining, days_left), 1_000),
        )
    };
    Simulation {
        state,
        daily,
        weekly: daily * 7,
    }
}

pub fn derive(target: i64, saved: i64, today: NaiveDate, target_date: NaiveDate) -> Derived {
    let saved = saved.max(0);
    Derived {
        remaining: (target - saved).max(0),
        percent: percent(saved, target),
        days_left: days_left_inclusive(today, target_date),
        simulation: simulate(target, saved, today, target_date),
    }
}

/// Field target yang sudah dinormalisasi. Pada `validate(.., require_all = false)` (PATCH)
/// field yang tidak dikirim tetap `None`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Fields {
    pub name: Option<String>,
    pub target_amount: Option<i64>,
    pub target_date: Option<NaiveDate>,
    pub accent: Option<String>,
    pub shape: Option<String>,
}

pub type FieldErrors = BTreeMap<String, String>;

/// GOAL-001/002 (`require_all = true`, buat baru) dan GOAL-004 (`false`, PATCH).
/// Semua kesalahan dikumpulkan sekaligus. `today` = hari ini di zona pengguna.
pub fn validate(
    mut input: Fields,
    today: NaiveDate,
    require_all: bool,
) -> Result<Fields, FieldErrors> {
    let mut errors = FieldErrors::new();
    let missing = |errors: &mut FieldErrors, key: &str| {
        errors.insert(key.to_string(), "Wajib diisi.".to_string());
    };

    match input.name.take() {
        Some(name) => {
            let name = name.trim().to_string();
            match name.chars().count() {
                0 => {
                    errors.insert("name".into(), "Nama tidak boleh kosong.".into());
                }
                n if n > NAME_MAX => {
                    errors.insert("name".into(), format!("Nama maksimal {NAME_MAX} karakter."));
                }
                _ => input.name = Some(name),
            }
        }
        None if require_all => missing(&mut errors, "name"),
        None => {}
    }

    match input.target_amount {
        Some(a) if !(AMOUNT_MIN..=AMOUNT_MAX).contains(&a) => {
            errors.insert(
                "target_amount".into(),
                "Nominal harus antara Rp 1.000 dan Rp 10.000.000.000.".into(),
            );
        }
        None if require_all => missing(&mut errors, "target_amount"),
        _ => {}
    }

    match input.target_date {
        Some(d) if d <= today => {
            errors.insert(
                "target_date".into(),
                "Tanggal target harus setelah hari ini.".into(),
            );
        }
        None if require_all => missing(&mut errors, "target_date"),
        _ => {}
    }

    match &input.accent {
        Some(a) if !valid_accent(a) => {
            errors.insert("accent".into(), "Warna tidak dikenal.".into());
        }
        None if require_all => missing(&mut errors, "accent"),
        _ => {}
    }
    match &input.shape {
        Some(s) if !valid_shape(s) => {
            errors.insert("shape".into(), "Bentuk tidak dikenal.".into());
        }
        None if require_all => missing(&mut errors, "shape"),
        _ => {}
    }

    if errors.is_empty() {
        Ok(input)
    } else {
        Err(errors)
    }
}

pub const PAGE_SIZE: i64 = 20;

/// Cursor keyset riwayat: `(occurred_at dalam mikrodetik UTC, id)` dari baris terakhir halaman.
/// Bentuknya `"<mikrodetik>.<uuid>"`; klien menganggapnya buram (opaque).
pub fn encode_cursor(micros: i64, id: uuid::Uuid) -> String {
    format!("{micros}.{id}")
}

pub fn decode_cursor(s: &str) -> Option<(i64, uuid::Uuid)> {
    let (micros, id) = s.split_once('.')?;
    // Hanya angka biasa dan uuid kanonik; menolak "+5", " 5", "5 " dan sejenisnya.
    if micros.is_empty() || !micros.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    // Hanya uuid kanonik berhyphen (36 karakter); menolak bentuk simple/urn/berkurung kurawal.
    if id.len() != 36 {
        return None;
    }
    Some((micros.parse().ok()?, uuid::Uuid::try_parse(id).ok()?))
}

pub const ENTRY_MIN: i64 = 1;
pub const ENTRY_MAX: i64 = 1_000_000_000;
pub const NOTE_MAX: usize = 80;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EntryKind {
    Deposit,
    Withdrawal,
}

impl EntryKind {
    pub fn as_str(self) -> &'static str {
        match self {
            EntryKind::Deposit => "deposit",
            EntryKind::Withdrawal => "withdrawal",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Entry {
    pub kind: EntryKind,
    pub amount: i64,
    pub note: Option<String>,
}

/// GOAL-010/011: jenis `deposit`/`withdrawal`, nominal Rp 1 – Rp 1.000.000.000, catatan opsional ≤ 80
/// karakter (di-trim; kosong dianggap tidak ada). Semua kesalahan dikumpulkan sekaligus.
pub fn validate_entry(
    kind: Option<&str>,
    amount: Option<i64>,
    note: Option<String>,
) -> Result<Entry, FieldErrors> {
    let mut errors = FieldErrors::new();
    let kind = match kind {
        Some("deposit") => Some(EntryKind::Deposit),
        Some("withdrawal") => Some(EntryKind::Withdrawal),
        Some(_) => {
            errors.insert("kind".into(), "Jenis harus deposit atau withdrawal.".into());
            None
        }
        None => {
            errors.insert("kind".into(), "Wajib diisi.".into());
            None
        }
    };
    let amount = match amount {
        Some(a) if (ENTRY_MIN..=ENTRY_MAX).contains(&a) => Some(a),
        Some(_) => {
            errors.insert(
                "amount".into(),
                "Nominal harus antara Rp 1 dan Rp 1.000.000.000.".into(),
            );
            None
        }
        None => {
            errors.insert("amount".into(), "Wajib diisi.".into());
            None
        }
    };
    let note = note.map(|n| n.trim().to_string()).filter(|n| !n.is_empty());
    if note.as_ref().is_some_and(|n| n.chars().count() > NOTE_MAX) {
        errors.insert(
            "note".into(),
            format!("Catatan maksimal {NOTE_MAX} karakter."),
        );
    }
    match (kind, amount) {
        (Some(kind), Some(amount)) if errors.is_empty() => Ok(Entry { kind, amount, note }),
        _ => Err(errors),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> NaiveDate {
        s.parse().unwrap()
    }

    const TODAY: &str = "2026-12-14";

    /// Tanggal target yang menghasilkan tepat `days` hari tersisa (inklusif hari ini).
    fn in_days(days: i64) -> NaiveDate {
        d(TODAY) + chrono::Duration::days(days - 1)
    }

    #[test]
    fn goal_020_021_laptop_4_2_juta_170_hari() {
        let s = simulate(4_200_000, 0, d(TODAY), in_days(170));
        assert_eq!(s.state, SimState::OnTrack);
        assert_eq!((s.daily, s.weekly), (25_000, 175_000));
    }

    #[test]
    fn goal_020_021_6_6_juta_132_hari() {
        let s = simulate(6_600_000, 0, d(TODAY), in_days(132));
        assert_eq!((s.daily, s.weekly), (50_000, 350_000));
    }

    #[test]
    fn goal_020_uses_remaining_not_target() {
        // Sisa 3.200.000 dari 4.200.000, 100 hari → 32.000.
        let s = simulate(4_200_000, 1_000_000, d(TODAY), in_days(100));
        assert_eq!(s.daily, 32_000);
    }

    #[test]
    fn goal_022_reached_when_saved_covers_target() {
        for saved in [4_200_000, 5_000_000] {
            let s = simulate(4_200_000, saved, d(TODAY), in_days(30));
            assert_eq!(
                s,
                Simulation {
                    state: SimState::Reached,
                    daily: 0,
                    weekly: 0
                }
            );
        }
    }

    #[test]
    fn goal_022_reached_wins_over_overdue() {
        let s = simulate(1_000_000, 1_000_000, d(TODAY), d("2026-12-01"));
        assert_eq!(s.state, SimState::Reached);
    }

    #[test]
    fn goal_023_overdue_when_target_date_passed() {
        let s = simulate(4_200_000, 100_000, d(TODAY), d("2026-12-13"));
        assert_eq!(
            s,
            Simulation {
                state: SimState::Overdue,
                daily: 0,
                weekly: 0
            }
        );
    }

    #[test]
    fn goal_020_target_today_counts_one_day() {
        let x = derive(1_000_000, 0, d(TODAY), d(TODAY));
        assert_eq!(x.days_left, 1);
        assert_eq!(x.simulation.state, SimState::OnTrack);
        assert_eq!(x.simulation.daily, 1_000_000);
    }

    #[test]
    fn goal_031_percent_is_floored_and_capped() {
        // 7.800.000 / 12.000.000 = 65%
        assert_eq!(
            derive(12_000_000, 7_800_000, d(TODAY), in_days(10)).percent,
            65
        );
        assert_eq!(derive(3, 1, d(TODAY), in_days(10)).percent, 33);
        assert_eq!(derive(1_000, 5_000, d(TODAY), in_days(10)).percent, 100);
        assert_eq!(derive(1_000, 0, d(TODAY), in_days(10)).percent, 0);
    }

    #[test]
    fn goal_031_remaining_and_days_left() {
        let x = derive(4_200_000, 1_500_000, d(TODAY), d("2026-12-13"));
        assert_eq!(x.remaining, 2_700_000);
        assert_eq!(x.days_left, 0, "kemarin → 0 (≤ 0 berarti lewat)");
        assert_eq!(derive(10_000, 20_000, d(TODAY), in_days(5)).remaining, 0);
    }

    #[test]
    fn goal_010_entry_bounds_and_note() {
        let ok = |a| validate_entry(Some("deposit"), Some(a), None).is_ok();
        assert!(ok(1) && ok(1_000_000_000));
        assert!(!ok(0) && !ok(-1) && !ok(1_000_000_001));
        let e = validate_entry(Some("withdrawal"), Some(5), Some("  gaji  ".into())).unwrap();
        assert_eq!(
            (e.kind, e.note.as_deref()),
            (EntryKind::Withdrawal, Some("gaji"))
        );
        let blank = validate_entry(Some("deposit"), Some(5), Some("   ".into())).unwrap();
        assert_eq!(blank.note, None);
        let long = validate_entry(Some("deposit"), Some(5), Some("a".repeat(81)));
        assert_eq!(keys(long.map(|_| Fields::default())), ["note"]);
        let max = validate_entry(Some("deposit"), Some(5), Some("é".repeat(80)));
        assert!(max.is_ok());
    }

    #[test]
    fn goal_010_entry_collects_all_errors_and_rejects_reversal_kind() {
        let err = validate_entry(Some("reversal"), Some(0), None).unwrap_err();
        assert_eq!(err.into_keys().collect::<Vec<_>>(), ["amount", "kind"]);
        let err = validate_entry(None, None, None).unwrap_err();
        assert_eq!(err.into_keys().collect::<Vec<_>>(), ["amount", "kind"]);
    }

    #[test]
    fn goal_013_cursor_round_trips_and_rejects_garbage() {
        let id = uuid::Uuid::now_v7();
        assert_eq!(
            decode_cursor(&encode_cursor(1_765_000_000_123_456, id)),
            Some((1_765_000_000_123_456, id))
        );
        for bad in [
            "",
            "abc",
            "123",
            "123.",
            ".5",
            "12.xyz",
            "-5.00000000-0000-0000-0000-000000000000",
            "+5.00000000-0000-0000-0000-000000000000",
            "99999999999999999999999.00000000-0000-0000-0000-000000000000",
            "5.00000000000000000000000000000000",
            " 5.00000000-0000-0000-0000-000000000000",
        ] {
            assert_eq!(decode_cursor(bad), None, "{bad:?}");
        }
    }

    fn full() -> Fields {
        Fields {
            name: Some("  Laptop Baru ".into()),
            target_amount: Some(4_200_000),
            target_date: Some(d("2027-06-01")),
            accent: Some("blue".into()),
            shape: Some("square".into()),
        }
    }

    fn keys(r: Result<Fields, FieldErrors>) -> Vec<String> {
        r.unwrap_err().into_keys().collect()
    }

    #[test]
    fn goal_001_valid_input_is_normalized() {
        let ok = validate(full(), d(TODAY), true).unwrap();
        assert_eq!(ok.name.as_deref(), Some("Laptop Baru"));
    }

    #[test]
    fn goal_001_boundaries_are_inclusive() {
        for amount in [AMOUNT_MIN, AMOUNT_MAX] {
            let mut f = full();
            f.target_amount = Some(amount);
            assert!(validate(f, d(TODAY), true).is_ok(), "{amount}");
        }
        let mut f = full();
        f.name = Some("a".repeat(40));
        f.target_date = Some(d("2026-12-15")); // besok
        assert!(validate(f, d(TODAY), true).is_ok());
    }

    #[test]
    fn goal_002_rejects_out_of_range_amount_and_non_future_date() {
        for amount in [0, 999, AMOUNT_MAX + 1, -5] {
            let mut f = full();
            f.target_amount = Some(amount);
            assert_eq!(
                keys(validate(f, d(TODAY), true)),
                ["target_amount"],
                "{amount}"
            );
        }
        for date in ["2026-12-14", "2026-12-13", "2020-01-01"] {
            let mut f = full();
            f.target_date = Some(d(date));
            assert_eq!(keys(validate(f, d(TODAY), true)), ["target_date"], "{date}");
        }
    }

    #[test]
    fn goal_002_collects_every_wrong_field() {
        let f = Fields {
            name: Some("   ".into()),
            target_amount: Some(1),
            target_date: Some(d(TODAY)),
            accent: Some("ungu".into()),
            shape: Some("hati".into()),
        };
        assert_eq!(
            keys(validate(f, d(TODAY), true)),
            ["accent", "name", "shape", "target_amount", "target_date"]
        );
    }

    #[test]
    fn goal_002_name_length_counts_characters() {
        let mut f = full();
        f.name = Some("é".repeat(40));
        assert!(validate(f, d(TODAY), true).is_ok());
        let mut f = full();
        f.name = Some("a".repeat(41));
        assert_eq!(keys(validate(f, d(TODAY), true)), ["name"]);
    }

    #[test]
    fn goal_001_create_requires_every_field() {
        assert_eq!(
            keys(validate(Fields::default(), d(TODAY), true)),
            ["accent", "name", "shape", "target_amount", "target_date"]
        );
    }

    #[test]
    fn goal_004_patch_may_omit_fields_but_validates_the_ones_sent() {
        assert!(validate(Fields::default(), d(TODAY), false).is_ok());
        let only_amount = Fields {
            target_amount: Some(5_000_000),
            ..Default::default()
        };
        assert!(validate(only_amount, d(TODAY), false).is_ok());
        let past = Fields {
            target_date: Some(d(TODAY)),
            ..Default::default()
        };
        assert_eq!(keys(validate(past, d(TODAY), false)), ["target_date"]);
    }
}
