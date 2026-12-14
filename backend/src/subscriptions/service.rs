//! Logika murni langganan (tanpa I/O): ekuivalen bulanan, majukan tanggal tagih, dan validasi input.
//! Aturan pembulatan: docs/glossary.md#pembulatan. SUB-001, 002, 004, 025, 028, 030.

use std::collections::BTreeMap;

use chrono::{DateTime, Datelike, Months, NaiveDate, Utc};
use chrono_tz::Tz;

use crate::{money::monthly_from_yearly, style::valid_accent, time::reminder_due_at};

pub const NAME_MAX: usize = 40;
pub const AMOUNT_MIN: i64 = 1_000;
pub const AMOUNT_MAX: i64 = 100_000_000;
pub const LABEL_MAX: usize = 24;
/// Panjang deret angka berurutan yang dianggap nomor kartu/rekening (SUB-002).
pub const SENSITIVE_DIGITS: usize = 8;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Cycle {
    Monthly,
    Yearly,
}

impl Cycle {
    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "monthly" => Some(Self::Monthly),
            "yearly" => Some(Self::Yearly),
            _ => None,
        }
    }
}

/// Ekuivalen bulanan satu langganan: tahunan dibulatkan ke atas (`ceil_div(harga, 12)`), SUB-030.
pub fn monthly_equivalent(amount: i64, cycle: Cycle) -> i64 {
    match cycle {
        Cycle::Monthly => amount,
        Cycle::Yearly => monthly_from_yearly(amount),
    }
}

fn months_per_cycle(cycle: Cycle) -> u32 {
    match cycle {
        Cycle::Monthly => 1,
        Cycle::Yearly => 12,
    }
}

/// Tanggal di bulan `first` (tanggal 1 suatu bulan) dengan hari `anchor_day`, dibatasi hari
/// terakhir bulan itu (SUB-025/028).
fn on_anchor_day(first: NaiveDate, anchor_day: u32) -> Option<NaiveDate> {
    let last = first.checked_add_months(Months::new(1))?.pred_opt()?.day();
    first.with_day(anchor_day.clamp(1, last))
}

/// Satu siklus ke depan (SUB-025, SUB-028). `anchor_day` = hari dalam bulan yang dipilih
/// pengguna (kolom `subscriptions.due_day`). Bulan/tahun dihitung dari `due`, harinya dari
/// jangkar yang dibatasi akhir bulan, jadi tanggal yang pernah terpotong kembali ke jangkarnya:
/// 31 Jan → 28 Feb → 31 Mar → 30 Apr, dan 29 Feb (tahunan) → 28 Feb → … → 29 Feb tahun kabisat.
pub fn advance_due_date(due: NaiveDate, cycle: Cycle, anchor_day: u32) -> NaiveDate {
    due.with_day(1)
        .and_then(|first| first.checked_add_months(Months::new(months_per_cycle(cycle))))
        .and_then(|first| on_anchor_day(first, anchor_day))
        .unwrap_or(due)
}

/// SUB-025/028: tanggal tagih berikutnya yang ≥ `today`, dengan memajukan siklus sebanyak yang
/// perlu (server mati berminggu-minggu tidak membuat langganan tertinggal). Tiap langkah memakai
/// [`advance_due_date`] dengan jangkar yang sama, jadi hasilnya identik dengan memajukan satu per
/// satu di tick terpisah. Tanggal yang belum lewat dikembalikan apa adanya.
pub fn roll_forward(due: NaiveDate, cycle: Cycle, anchor_day: u32, today: NaiveDate) -> NaiveDate {
    let mut next = due;
    // Batas pengaman: 100 tahun bulanan. Tanggal yang tak terhitung dikembalikan apa adanya.
    for _ in 0..1_200 {
        if next >= today {
            break;
        }
        let stepped = advance_due_date(next, cycle, anchor_day);
        if stepped == next {
            return due;
        }
        next = stepped;
    }
    next
}

/// Kapan pengingat H-3 harus dikirim (SUB-020/021): `(tanggal tagih − 3 hari) 09:00` di zona
/// pengguna. Bila waktu itu sudah lewat tetapi tagihnya belum, kirim secepatnya (`now`), yaitu
/// pada siklus job berikutnya. Pemanggil memastikan `due ≥ hari ini`.
pub fn schedule_at(due: NaiveDate, tz: Tz, now: DateTime<Utc>) -> DateTime<Utc> {
    reminder_due_at(due, tz).max(now)
}

/// SUB-002: apakah teks memuat `SENSITIVE_DIGITS` angka atau lebih secara berurutan.
/// Spasi, tanda hubung, dan titik di antara angka tidak memutus deret, karena nomor kartu dan
/// rekening lazim ditulis `4111 1111 1111 1111` atau `0812-3456-7890`. Huruf atau tanda lain memutusnya.
pub fn looks_sensitive(label: &str) -> bool {
    let mut run = 0;
    for c in label.chars() {
        match c {
            '0'..='9' => {
                run += 1;
                if run >= SENSITIVE_DIGITS {
                    return true;
                }
            }
            ' ' | '-' | '.' => {}
            _ => run = 0,
        }
    }
    false
}

/// Field langganan. `payment_label`: `None` = tidak dikirim, `Some(None)` = dikosongkan.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Fields {
    pub name: Option<String>,
    pub amount: Option<i64>,
    pub cycle: Option<String>,
    pub next_due_date: Option<NaiveDate>,
    pub payment_label: Option<Option<String>>,
    pub accent: Option<String>,
    pub auto_renew: Option<bool>,
}

pub type FieldErrors = BTreeMap<String, String>;

#[derive(Debug, PartialEq, Eq)]
pub enum Invalid {
    /// `422 VALIDATION_FAILED` dengan daftar field.
    Fields(FieldErrors),
    /// `422 PAYMENT_LABEL_LOOKS_SENSITIVE` (SUB-002). Hanya dilaporkan bila field lain valid.
    SensitiveLabel,
}

/// SUB-001/002 (`require_all = true`) dan SUB-004 (`false`, PATCH). `today` = hari ini di zona pengguna.
pub fn validate(mut input: Fields, today: NaiveDate, require_all: bool) -> Result<Fields, Invalid> {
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

    match input.amount {
        Some(a) if !(AMOUNT_MIN..=AMOUNT_MAX).contains(&a) => {
            errors.insert(
                "amount".into(),
                "Nominal harus antara Rp 1.000 dan Rp 100.000.000.".into(),
            );
        }
        None if require_all => missing(&mut errors, "amount"),
        _ => {}
    }

    match &input.cycle {
        Some(c) if Cycle::parse(c).is_none() => {
            errors.insert("cycle".into(), "Siklus harus monthly atau yearly.".into());
        }
        None if require_all => missing(&mut errors, "cycle"),
        _ => {}
    }

    match input.next_due_date {
        Some(d) if d < today => {
            errors.insert(
                "next_due_date".into(),
                "Tanggal tagih tidak boleh sebelum hari ini.".into(),
            );
        }
        None if require_all => missing(&mut errors, "next_due_date"),
        _ => {}
    }

    match &input.accent {
        Some(a) if !valid_accent(a) => {
            errors.insert("accent".into(), "Warna tidak dikenal.".into());
        }
        None if require_all => missing(&mut errors, "accent"),
        _ => {}
    }

    // Label kosong sama dengan tidak ada label.
    let mut sensitive = false;
    input.payment_label = input.payment_label.map(|label| {
        let label = label
            .map(|l| l.trim().to_string())
            .filter(|l| !l.is_empty())?;
        if label.chars().count() > LABEL_MAX {
            errors.insert(
                "payment_label".into(),
                format!("Label maksimal {LABEL_MAX} karakter."),
            );
        } else if looks_sensitive(&label) {
            sensitive = true;
        }
        Some(label)
    });

    if !errors.is_empty() {
        Err(Invalid::Fields(errors))
    } else if sensitive {
        Err(Invalid::SensitiveLabel)
    } else {
        Ok(input)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(y: i32, m: u32, day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(y, m, day).unwrap()
    }

    const TODAY: (i32, u32, u32) = (2026, 12, 14);
    fn today() -> NaiveDate {
        d(TODAY.0, TODAY.1, TODAY.2)
    }

    #[test]
    fn sub_030_monthly_equivalent_rounds_yearly_up() {
        assert_eq!(monthly_equivalent(186_000, Cycle::Monthly), 186_000);
        assert_eq!(monthly_equivalent(300_000, Cycle::Yearly), 25_000);
        assert_eq!(monthly_equivalent(300_001, Cycle::Yearly), 25_001);
        assert_eq!(monthly_equivalent(1_000, Cycle::Yearly), 84);
    }

    #[test]
    fn sub_025_advance_clamps_to_month_end() {
        assert_eq!(
            advance_due_date(d(2027, 1, 31), Cycle::Monthly, 31),
            d(2027, 2, 28)
        );
        assert_eq!(
            advance_due_date(d(2028, 1, 31), Cycle::Monthly, 31),
            d(2028, 2, 29)
        );
        assert_eq!(
            advance_due_date(d(2027, 3, 31), Cycle::Monthly, 31),
            d(2027, 4, 30)
        );
    }

    #[test]
    fn sub_025_advance_leap_day_yearly() {
        assert_eq!(
            advance_due_date(d(2028, 2, 29), Cycle::Yearly, 29),
            d(2029, 2, 28)
        );
        assert_eq!(
            advance_due_date(d(2027, 2, 28), Cycle::Yearly, 28),
            d(2028, 2, 28)
        );
    }

    #[test]
    fn sub_025_advance_crosses_year_boundary() {
        assert_eq!(
            advance_due_date(d(2026, 12, 16), Cycle::Monthly, 16),
            d(2027, 1, 16)
        );
        assert_eq!(
            advance_due_date(d(2026, 12, 16), Cycle::Yearly, 16),
            d(2027, 12, 16)
        );
    }

    #[test]
    fn sub_002_detects_runs_of_eight_digits() {
        for bad in [
            "4111111111111111",
            "Rek 12345678",
            "BCA 0123456789 utama",
            "x12345678",
            // dipisah spasi, tanda hubung, atau titik
            "4111 1111 1111 1111",
            "0812-3456-7890",
            "1234 5678",
            "12-34-56-78",
            "1234.5678",
            "Kartu 2024 2025",
        ] {
            assert!(looks_sensitive(bad), "{bad}");
        }
        for ok in [
            "Gopay Auto",
            "Kartu 1234567",
            "1234 567",
            "",
            "Visa *1234",
            "Visa 1234 utama 5678",
            "v1.2 plan 2026",
            "Tgl 25 - akun 12",
        ] {
            assert!(!looks_sensitive(ok), "{ok}");
        }
        // angka bukan ASCII (mis. Arab-Indic) tidak dihitung; sengaja mengikuti spec "digit"
        assert!(!looks_sensitive("١٢٣٤٥٦٧٨"));
    }

    #[test]
    fn sub_025_roll_forward_one_cycle_when_just_overdue() {
        assert_eq!(
            roll_forward(d(2026, 12, 16), Cycle::Monthly, 16, d(2026, 12, 17)),
            d(2027, 1, 16)
        );
        assert_eq!(
            roll_forward(d(2026, 12, 16), Cycle::Yearly, 16, d(2026, 12, 17)),
            d(2027, 12, 16)
        );
    }

    #[test]
    fn sub_025_roll_forward_leaves_future_and_today_untouched() {
        assert_eq!(
            roll_forward(d(2026, 12, 17), Cycle::Monthly, 17, d(2026, 12, 17)),
            d(2026, 12, 17)
        );
        assert_eq!(
            roll_forward(d(2027, 3, 1), Cycle::Monthly, 1, d(2026, 12, 17)),
            d(2027, 3, 1)
        );
    }

    #[test]
    fn sub_025_roll_forward_catches_up_after_long_downtime() {
        // 16 Sep tertinggal 3 siklus bulanan: Okt, Nov, Des (16 Des < 17 Des) → 16 Jan
        assert_eq!(
            roll_forward(d(2026, 9, 16), Cycle::Monthly, 16, d(2026, 12, 17)),
            d(2027, 1, 16)
        );
        assert_eq!(
            roll_forward(d(2023, 6, 1), Cycle::Yearly, 1, d(2026, 12, 17)),
            d(2027, 6, 1)
        );
    }

    #[test]
    fn sub_025_roll_forward_keeps_the_anchor_day_within_one_jump() {
        // 31 Jan → Feb 28 hanya bila Feb yang dituju; lompat ke Mei tetap tanggal 31
        assert_eq!(
            roll_forward(d(2027, 1, 31), Cycle::Monthly, 31, d(2027, 2, 1)),
            d(2027, 2, 28)
        );
        assert_eq!(
            roll_forward(d(2027, 1, 31), Cycle::Monthly, 31, d(2027, 5, 15)),
            d(2027, 5, 31)
        );
        assert_eq!(
            roll_forward(d(2028, 2, 29), Cycle::Yearly, 29, d(2028, 3, 1)),
            d(2029, 2, 28)
        );
        assert_eq!(
            roll_forward(d(2028, 2, 29), Cycle::Yearly, 29, d(2032, 3, 1)),
            d(2033, 2, 28)
        );
        assert_eq!(
            roll_forward(d(2028, 2, 29), Cycle::Yearly, 29, d(2031, 3, 1)),
            d(2032, 2, 29)
        );
    }

    /// Majukan `n` kali satu siklus, seperti rollover harian yang memajukan satu per satu.
    fn advance_n(due: NaiveDate, cycle: Cycle, anchor: u32, n: usize) -> Vec<NaiveDate> {
        std::iter::successors(Some(due), |&x| Some(advance_due_date(x, cycle, anchor)))
            .skip(1)
            .take(n)
            .collect()
    }

    #[test]
    fn sub_028_monthly_returns_to_anchor_after_short_month() {
        assert_eq!(
            advance_n(d(2027, 1, 31), Cycle::Monthly, 31, 4),
            [
                d(2027, 2, 28),
                d(2027, 3, 31),
                d(2027, 4, 30),
                d(2027, 5, 31)
            ]
        );
        // tahun kabisat: Feb 29, lalu kembali ke 31
        assert_eq!(
            advance_n(d(2028, 1, 31), Cycle::Monthly, 31, 2),
            [d(2028, 2, 29), d(2028, 3, 31)]
        );
        // tanggal tersimpan yang sudah terpotong ditarik kembali oleh jangkar
        assert_eq!(
            advance_due_date(d(2027, 2, 28), Cycle::Monthly, 31),
            d(2027, 3, 31)
        );
    }

    #[test]
    fn sub_028_anchor_30_in_february() {
        assert_eq!(
            advance_n(d(2027, 1, 30), Cycle::Monthly, 30, 3),
            [d(2027, 2, 28), d(2027, 3, 30), d(2027, 4, 30)]
        );
        assert_eq!(
            advance_n(d(2028, 1, 30), Cycle::Monthly, 30, 2),
            [d(2028, 2, 29), d(2028, 3, 30)]
        );
    }

    #[test]
    fn sub_028_yearly_leap_day_returns_in_next_leap_year() {
        assert_eq!(
            advance_n(d(2028, 2, 29), Cycle::Yearly, 29, 4),
            [
                d(2029, 2, 28),
                d(2030, 2, 28),
                d(2031, 2, 28),
                d(2032, 2, 29)
            ]
        );
        // jangkar 31 tahunan: tetap 31 di bulan yang panjang
        assert_eq!(
            advance_n(d(2027, 1, 31), Cycle::Yearly, 31, 2),
            [d(2028, 1, 31), d(2029, 1, 31)]
        );
    }

    #[test]
    fn sub_028_anchor_up_to_28_never_moves() {
        for anchor in 1..=28 {
            let start = d(2026, 12, anchor);
            for x in advance_n(start, Cycle::Monthly, anchor, 30) {
                assert_eq!(x.day(), anchor, "{start} → {x}");
            }
            for x in advance_n(start, Cycle::Yearly, anchor, 8) {
                assert_eq!((x.month(), x.day()), (12, anchor), "{start} → {x}");
            }
        }
    }

    #[test]
    fn sub_028_roll_forward_many_cycles_matches_stepwise() {
        // server mati berbulan-bulan: satu lompatan = memajukan satu per satu
        for (start, cycle, anchor) in [
            (d(2027, 1, 31), Cycle::Monthly, 31),
            (d(2027, 2, 28), Cycle::Monthly, 31),
            (d(2027, 1, 30), Cycle::Monthly, 30),
            (d(2027, 1, 29), Cycle::Monthly, 29),
            (d(2026, 12, 16), Cycle::Monthly, 16),
            (d(2028, 2, 29), Cycle::Yearly, 29),
            (d(2029, 2, 28), Cycle::Yearly, 29),
        ] {
            let steps = advance_n(start, cycle, anchor, 60);
            for (i, &expected) in steps.iter().enumerate() {
                // hari ini = satu hari setelah tagih sebelumnya → harus mendarat di `expected`
                let prev = if i == 0 { start } else { steps[i - 1] };
                let today = prev.succ_opt().unwrap();
                assert_eq!(
                    roll_forward(start, cycle, anchor, today),
                    expected,
                    "{start} jangkar {anchor}, hari ini {today}"
                );
                assert_eq!(roll_forward(start, cycle, anchor, expected), expected);
            }
        }
        assert_eq!(
            roll_forward(d(2027, 2, 28), Cycle::Monthly, 31, d(2027, 7, 1)),
            d(2027, 7, 31)
        );
    }

    fn utc(y: i32, m: u32, day: u32, h: u32) -> DateTime<Utc> {
        use chrono::TimeZone;
        Utc.with_ymd_and_hms(y, m, day, h, 0, 0).unwrap()
    }

    #[test]
    fn sub_020_reminder_is_three_days_before_at_nine_local() {
        let jkt = chrono_tz::Asia::Jakarta;
        // tagih 20 Des → 17 Des 09:00 WIB = 02:00 UTC
        let at = schedule_at(d(2026, 12, 20), jkt, utc(2026, 12, 14, 3));
        assert_eq!(at, utc(2026, 12, 17, 2));
        // zona lain: 09:00 WITA (UTC+8) = 01:00 UTC
        let at = schedule_at(
            d(2026, 12, 20),
            chrono_tz::Asia::Makassar,
            utc(2026, 12, 14, 3),
        );
        assert_eq!(at, utc(2026, 12, 17, 1));
    }

    #[test]
    fn sub_021_overdue_reminder_is_sent_asap_not_in_the_past() {
        let jkt = chrono_tz::Asia::Jakarta;
        let now = utc(2026, 12, 16, 5);
        // tagih 17 Des → H-3 jatuh 14 Des 09:00, sudah lewat → sekarang
        assert_eq!(schedule_at(d(2026, 12, 17), jkt, now), now);
        // tagih hari ini juga langsung
        assert_eq!(schedule_at(d(2026, 12, 16), jkt, now), now);
        // tepat pada waktu H-3 tidak digeser
        assert_eq!(
            schedule_at(d(2026, 12, 19), jkt, utc(2026, 12, 16, 2)),
            utc(2026, 12, 16, 2)
        );
    }

    fn full() -> Fields {
        Fields {
            name: Some("  Netflix ".into()),
            amount: Some(186_000),
            cycle: Some("monthly".into()),
            next_due_date: Some(d(2026, 12, 20)),
            payment_label: Some(Some(" Gopay Auto ".into())),
            accent: Some("red".into()),
            auto_renew: None,
        }
    }

    fn keys(r: Result<Fields, Invalid>) -> Vec<String> {
        match r.unwrap_err() {
            Invalid::Fields(f) => f.into_keys().collect(),
            Invalid::SensitiveLabel => vec!["SENSITIVE".into()],
        }
    }

    #[test]
    fn sub_001_valid_input_is_normalized() {
        let ok = validate(full(), today(), true).unwrap();
        assert_eq!(ok.name.as_deref(), Some("Netflix"));
        assert_eq!(ok.payment_label, Some(Some("Gopay Auto".into())));
    }

    #[test]
    fn sub_001_boundaries_and_due_today() {
        for amount in [AMOUNT_MIN, AMOUNT_MAX] {
            let mut f = full();
            f.amount = Some(amount);
            assert!(validate(f, today(), true).is_ok(), "{amount}");
        }
        let mut f = full();
        f.next_due_date = Some(today()); // hari ini diperbolehkan (≥ hari ini)
        f.payment_label = None;
        assert!(validate(f, today(), true).is_ok());
        let mut f = full();
        f.payment_label = Some(Some("a".repeat(24)));
        assert!(validate(f, today(), true).is_ok());
    }

    #[test]
    fn sub_001_rejects_each_bad_field() {
        type Mutate = fn(&mut Fields);
        let cases: [(&str, Mutate); 5] = [
            ("amount", |f| f.amount = Some(999)),
            ("amount", |f| f.amount = Some(AMOUNT_MAX + 1)),
            ("cycle", |f| f.cycle = Some("weekly".into())),
            ("next_due_date", |f| f.next_due_date = Some(d(2026, 12, 13))),
            ("accent", |f| f.accent = Some("ungu".into())),
        ];
        for (key, mutate) in cases {
            let mut f = full();
            mutate(&mut f);
            assert_eq!(keys(validate(f, today(), true)), [key]);
        }
        let mut f = full();
        f.name = Some("a".repeat(41));
        assert_eq!(keys(validate(f, today(), true)), ["name"]);
        let mut f = full();
        f.payment_label = Some(Some("a".repeat(25)));
        assert_eq!(keys(validate(f, today(), true)), ["payment_label"]);
    }

    #[test]
    fn sub_001_create_requires_core_fields_but_not_label_or_renew() {
        assert_eq!(
            keys(validate(Fields::default(), today(), true)),
            ["accent", "amount", "cycle", "name", "next_due_date"]
        );
    }

    #[test]
    fn sub_002_sensitive_label_has_its_own_error_but_field_errors_win() {
        let mut f = full();
        f.payment_label = Some(Some("Kartu 4111111111111111".into()));
        assert_eq!(
            validate(f.clone(), today(), true),
            Err(Invalid::SensitiveLabel)
        );
        f.amount = Some(1);
        assert_eq!(keys(validate(f, today(), true)), ["amount"]);
    }

    #[test]
    fn sub_001_blank_label_means_no_label() {
        let mut f = full();
        f.payment_label = Some(Some("   ".into()));
        assert_eq!(
            validate(f, today(), true).unwrap().payment_label,
            Some(None)
        );
    }

    #[test]
    fn sub_004_patch_may_omit_fields_clear_label_and_validates_sent_ones() {
        assert!(validate(Fields::default(), today(), false).is_ok());
        let clear = Fields {
            payment_label: Some(None),
            ..Default::default()
        };
        assert_eq!(
            validate(clear, today(), false).unwrap().payment_label,
            Some(None)
        );
        let past = Fields {
            next_due_date: Some(d(2026, 1, 1)),
            ..Default::default()
        };
        assert_eq!(keys(validate(past, today(), false)), ["next_due_date"]);
    }
}
