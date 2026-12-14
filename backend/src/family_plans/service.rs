//! Aturan murni family plan: iuran per slot, beban host, dan periode berjalan.
//! Pembulatan: docs/glossary.md#pembulatan. FAM-010, FAM-011, FAM-023.

use std::collections::BTreeMap;

use chrono::{DateTime, Utc};
use chrono_tz::Tz;

use crate::{
    money::{ceil_div, ceil_to},
    time::today_in,
};

pub const NAME_MAX: usize = 40;
pub const MEMBER_NAME_MAX: usize = 24;
pub const PRICE_MIN: i64 = 1_000;
pub const PRICE_MAX: i64 = 10_000_000;
pub const SLOTS_MIN: i64 = 2;
pub const SLOTS_MAX: i64 = 10;

pub type FieldErrors = BTreeMap<String, String>;

/// Field plan yang sudah bersih (di-trim).
#[derive(Debug, Default, PartialEq, Eq)]
pub struct PlanFields {
    pub name: Option<String>,
    pub price: Option<i64>,
    pub total_slots: Option<i64>,
}

/// FAM-001. Hanya field yang diberikan yang diperiksa; `require_*` mewajibkan kehadirannya.
/// Semua kesalahan dikumpulkan sekaligus.
pub fn validate_plan(
    name: Option<String>,
    price: Option<i64>,
    total_slots: Option<i64>,
    require_name: bool,
    require_price: bool,
    require_slots: bool,
) -> Result<PlanFields, FieldErrors> {
    let mut e = FieldErrors::new();
    let missing = || "Wajib diisi.".to_string();
    let name = match name.map(|n| n.trim().to_string()) {
        None if require_name => {
            e.insert("name".into(), missing());
            None
        }
        None => None,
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
    match price {
        None if require_price => {
            e.insert("price".into(), missing());
        }
        Some(p) if !(PRICE_MIN..=PRICE_MAX).contains(&p) => {
            e.insert(
                "price".into(),
                "Harga harus antara Rp 1.000 dan Rp 10.000.000.".into(),
            );
        }
        _ => {}
    }
    match total_slots {
        None if require_slots => {
            e.insert("total_slots".into(), missing());
        }
        Some(n) if !(SLOTS_MIN..=SLOTS_MAX).contains(&n) => {
            e.insert(
                "total_slots".into(),
                "Jumlah slot harus antara 2 dan 10.".into(),
            );
        }
        _ => {}
    }
    if e.is_empty() {
        Ok(PlanFields {
            name,
            price,
            total_slots,
        })
    } else {
        Err(e)
    }
}

/// FAM-004/006: nama anggota slot 1–24 karakter setelah di-trim.
pub fn validate_member_name(name: Option<String>) -> Result<String, FieldErrors> {
    let msg = match name.map(|n| n.trim().to_string()) {
        None => "Wajib diisi.".to_string(),
        Some(n) if n.is_empty() => "Nama tidak boleh kosong.".to_string(),
        Some(n) if n.chars().count() > MEMBER_NAME_MAX => {
            format!("Nama maksimal {MEMBER_NAME_MAX} karakter.")
        }
        Some(n) => return Ok(n),
    };
    Err([("display_name".to_string(), msg)].into())
}

/// FAM-021: status tujuan yang sah dari klien.
pub fn parse_status(s: Option<&str>) -> Result<&'static str, FieldErrors> {
    match s {
        Some("paid") => Ok("paid"),
        Some("unpaid") => Ok("unpaid"),
        _ => Err([(
            "status".to_string(),
            "Harus 'paid' atau 'unpaid'.".to_string(),
        )]
        .into()),
    }
}

/// FAM-021: hanya periode berjalan yang boleh diubah. Bentuk salah dan periode lain sama-sama 422.
pub fn check_period(requested: &str, current: &str) -> Result<(), FieldErrors> {
    let msg = if !is_valid_period(requested) {
        "Format periode harus YYYY-MM."
    } else if requested != current {
        "Hanya periode berjalan yang bisa diubah."
    } else {
        return Ok(());
    };
    Err([("period".to_string(), msg.to_string())].into())
}

/// FAM-004: nomor slot terkecil yang masih kosong dalam 1..=`total_slots`, atau `None` bila penuh.
pub fn first_free_slot(taken: &[i16], total_slots: i64) -> Option<i16> {
    (1..=total_slots as i16).find(|n| !taken.contains(n))
}

/// FAM-002/003: harga plan yang tertaut = ekuivalen bulanan langganan, dan harus muat di rentang
/// harga plan (keputusan: di luar rentang ditolak, bukan dipotong).
pub fn linked_price(monthly_equivalent: i64) -> Result<i64, &'static str> {
    if (PRICE_MIN..=PRICE_MAX).contains(&monthly_equivalent) {
        Ok(monthly_equivalent)
    } else {
        Err(
            "Ekuivalen bulanan langganan harus antara Rp 1.000 dan Rp 10.000.000 agar bisa dipakai di family plan.",
        )
    }
}

/// FAM-010: harga dibagi rata ke SEMUA slot (terisi atau kosong), dibulatkan ke atas ke Rp 100.
pub fn share_per_slot(price: i64, total_slots: i64) -> i64 {
    ceil_to(ceil_div(price, total_slots), 100)
}

/// FAM-011: `price − share × (filled − 1)`, minimal 0. Slot host dihitung terisi, jadi
/// `filled ≥ 1`; selisih pembulatan ke atas bisa membuat hasil mentahnya negatif.
pub fn host_net_cost(price: i64, total_slots: i64, filled_slots: i64) -> i64 {
    let others = (filled_slots - 1).max(0);
    (price - share_per_slot(price, total_slots) * others).max(0)
}

/// FAM-020/023: periode berjalan `YYYY-MM` di zona host. Berganti bulan = periode baru, jadi
/// semua anggota non-host otomatis `unpaid` tanpa job (barisnya belum ada).
pub fn current_period(tz: Tz, now: DateTime<Utc>) -> String {
    today_in(tz, now).format("%Y-%m").to_string()
}

/// Bentuk periode yang sah: `YYYY-MM`, bulan 01–12 (sama dengan CHECK di migrasi).
pub fn is_valid_period(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 7
        && b[4] == b'-'
        && b[..4].iter().all(u8::is_ascii_digit)
        && matches!(
            &s[5..],
            "01" | "02" | "03" | "04" | "05" | "06" | "07" | "08" | "09" | "10" | "11" | "12"
        )
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::TimeZone;

    #[test]
    fn fam_001_valid_and_boundary_values() {
        let ok = validate_plan(
            Some("  Netflix ".into()),
            Some(1_000),
            Some(2),
            true,
            true,
            true,
        );
        assert_eq!(
            ok,
            Ok(PlanFields {
                name: Some("Netflix".into()),
                price: Some(1_000),
                total_slots: Some(2)
            })
        );
        assert!(
            validate_plan(
                Some("x".repeat(40)),
                Some(10_000_000),
                Some(10),
                true,
                true,
                true
            )
            .is_ok()
        );
    }

    #[test]
    fn fam_001_rejects_bad_values_and_reports_all_fields() {
        let e = validate_plan(Some(" ".into()), Some(999), Some(1), true, true, true).unwrap_err();
        assert_eq!(
            e.keys().map(String::as_str).collect::<Vec<_>>(),
            ["name", "price", "total_slots"]
        );
        let e = validate_plan(
            Some("x".repeat(41)),
            Some(10_000_001),
            Some(11),
            true,
            true,
            true,
        )
        .unwrap_err();
        assert_eq!(e.len(), 3);
        let e = validate_plan(None, None, None, true, true, true).unwrap_err();
        assert_eq!(e.len(), 3);
        // PATCH: yang tidak dikirim tidak diwajibkan; yang dikirim tetap diperiksa
        assert_eq!(
            validate_plan(None, None, None, false, false, false),
            Ok(PlanFields::default())
        );
        assert!(
            validate_plan(None, Some(0), None, false, false, false)
                .unwrap_err()
                .contains_key("price")
        );
        // harga tidak wajib bila plan tertaut ke langganan
        assert!(validate_plan(Some("A".into()), None, Some(4), true, false, true).is_ok());
    }

    #[test]
    fn fam_021_status_and_period_rules() {
        assert_eq!(parse_status(Some("paid")), Ok("paid"));
        assert_eq!(parse_status(Some("unpaid")), Ok("unpaid"));
        for bad in [None, Some("PAID"), Some(""), Some("lunas")] {
            assert!(parse_status(bad).unwrap_err().contains_key("status"));
        }
        assert!(check_period("2026-12", "2026-12").is_ok());
        for bad in ["2026-11", "2027-12", "2026-13", "202612", ""] {
            assert!(
                check_period(bad, "2026-12")
                    .unwrap_err()
                    .contains_key("period"),
                "{bad:?}"
            );
        }
    }

    #[test]
    fn fam_004_member_name_rules() {
        assert_eq!(
            validate_member_name(Some("  Dewi ".into())),
            Ok("Dewi".into())
        );
        assert!(validate_member_name(Some("x".repeat(24))).is_ok());
        for bad in [None, Some("  ".into()), Some("x".repeat(25))] {
            assert!(
                validate_member_name(bad)
                    .unwrap_err()
                    .contains_key("display_name")
            );
        }
    }

    #[test]
    fn fam_004_picks_the_smallest_free_slot_and_none_when_full() {
        assert_eq!(first_free_slot(&[1], 4), Some(2));
        assert_eq!(first_free_slot(&[1, 2, 3], 4), Some(4));
        assert_eq!(
            first_free_slot(&[1, 3, 4], 4),
            Some(2),
            "slot yang dikosongkan terisi lebih dulu"
        );
        assert_eq!(first_free_slot(&[1, 2, 3, 4], 4), None);
        assert_eq!(first_free_slot(&[1, 2], 2), None);
        assert_eq!(
            first_free_slot(&[1, 9], 4),
            Some(2),
            "nomor di luar rentang tidak dihitung"
        );
    }

    #[test]
    fn fam_002_linked_price_must_fit_the_plan_range() {
        assert_eq!(linked_price(186_000), Ok(186_000));
        assert_eq!(linked_price(1_000), Ok(1_000));
        assert_eq!(linked_price(10_000_000), Ok(10_000_000));
        assert!(linked_price(999).is_err());
        assert!(linked_price(10_000_001).is_err());
        assert!(
            linked_price(84).is_err(),
            "Rp 1.000/tahun → ekuivalen Rp 84"
        );
    }

    #[test]
    fn fam_010_011_table_from_the_design() {
        // (harga, slot, terisi, share, host_net)
        let rows = [
            (186_000, 4, 4, 46_500, 46_500),
            (86_900, 6, 5, 14_500, 28_900),
            (100_000, 3, 1, 33_400, 100_000),
            (50_000, 2, 2, 25_000, 25_000),
        ];
        for (price, total, filled, share, net) in rows {
            assert_eq!(share_per_slot(price, total), share, "share {price}/{total}");
            assert_eq!(
                host_net_cost(price, total, filled),
                net,
                "net {price}/{total}/{filled}"
            );
        }
    }

    #[test]
    fn fam_010_share_is_a_multiple_of_100_and_never_below_the_exact_split() {
        for price in (1_000..=200_000).step_by(1_337) {
            for total in 2..=10 {
                let s = share_per_slot(price, total);
                assert_eq!(s % 100, 0);
                assert!(s * total >= price, "{price}/{total}");
                assert!(
                    s * total < price + 100 * total + total,
                    "{price}/{total}: kelebihan wajar"
                );
            }
        }
    }

    #[test]
    fn fam_011_host_cost_never_goes_negative() {
        // pembulatan ke atas: 1.050 / 10 = 105 → 200; 9 × 200 = 1.800 > 1.050
        assert_eq!(share_per_slot(1_050, 10), 200);
        assert_eq!(host_net_cost(1_050, 10, 10), 0);
    }

    #[test]
    fn fam_011_host_alone_pays_the_full_price_and_filled_zero_is_treated_as_one() {
        assert_eq!(host_net_cost(186_000, 4, 1), 186_000);
        assert_eq!(host_net_cost(186_000, 4, 0), 186_000);
    }

    #[test]
    fn fam_011_each_filled_slot_lowers_the_host_cost() {
        let costs: Vec<i64> = (1..=4).map(|f| host_net_cost(186_000, 4, f)).collect();
        assert_eq!(costs, [186_000, 139_500, 93_000, 46_500]);
    }

    #[test]
    fn fam_023_period_is_the_month_in_the_hosts_zone() {
        let jkt: Tz = "Asia/Jakarta".parse().unwrap();
        let la: Tz = "America/Los_Angeles".parse().unwrap();
        // 31 Des 2026 17:00 UTC = 1 Jan 2027 00:00 WIB = 31 Des 09:00 PST
        let t = Utc.with_ymd_and_hms(2026, 12, 31, 17, 0, 0).unwrap();
        assert_eq!(current_period(jkt, t), "2027-01");
        assert_eq!(current_period(la, t), "2026-12");
        let just_before = Utc.with_ymd_and_hms(2026, 12, 31, 16, 59, 59).unwrap();
        assert_eq!(current_period(jkt, just_before), "2026-12");
        assert_eq!(
            current_period(jkt, Utc.with_ymd_and_hms(2026, 3, 5, 0, 0, 0).unwrap()),
            "2026-03"
        );
    }

    #[test]
    fn fam_020_period_shape_matches_the_database_check() {
        for ok in ["2026-12", "2026-01", "1999-09"] {
            assert!(is_valid_period(ok), "{ok}");
        }
        for bad in [
            "",
            "2026-13",
            "2026-00",
            "2026-1",
            "202612",
            "26-12",
            "2026-12-01",
            "abcd-12",
            "2026/12",
            " 2026-12",
            "2026-1２",
        ] {
            assert!(!is_valid_period(bad), "{bad:?}");
        }
    }
}
