//! Notifikasi brankas lewat outbox `reminders` (ADR-0004): setoran anggota (VLT-030) dan target
//! tercapai (VLT-031). Penyisipan satu transaksi dengan setoran; isi dirender saat kirim.

use sqlx::PgPool;
use uuid::Uuid;

use super::NET;
use crate::{
    error::AppResult,
    money::format_rupiah,
    notify::{Push, Reminder, Render},
};

/// Nilai tetap untuk `vault_reached`: bersama `UNIQUE (user, kind, ref, due_at)` ini menjamin satu
/// anggota hanya pernah dijadwalkan sekali per brankas, sekalipun total naik-turun karena
/// pembatalan. Loop menganggap `due_at` lampau sebagai "kirim sekarang".
const REACHED_DUE_AT: &str = "1970-01-01T00:00:00Z";

/// VLT-030: satu pengingat untuk setiap anggota LAIN dari penyetor.
pub(super) async fn enqueue_deposit(
    tx: &mut sqlx::PgConnection,
    vault_id: Uuid,
    deposit_id: Uuid,
    depositor: Uuid,
) -> AppResult<()> {
    sqlx::query(
        "INSERT INTO reminders (id, user_id, kind, ref_id, due_at)
         SELECT gen_random_uuid(), m.user_id, 'vault_deposit', $2, now()
         FROM vault_members m WHERE m.vault_id = $1 AND m.user_id <> $3
         ON CONFLICT (user_id, kind, ref_id, due_at) DO NOTHING",
    )
    .bind(vault_id)
    .bind(deposit_id)
    .bind(depositor)
    .execute(&mut *tx)
    .await?;
    Ok(())
}

/// VLT-031: bila total bersih sudah ≥ target, jadwalkan satu pengingat per anggota (termasuk
/// penyetor). Idempoten: dipanggil setelah setiap setoran, hanya yang pertama yang menyisipkan.
pub(super) async fn enqueue_reached_if_needed(
    tx: &mut sqlx::PgConnection,
    vault_id: Uuid,
) -> AppResult<()> {
    let sql = format!(
        "INSERT INTO reminders (id, user_id, kind, ref_id, due_at)
         SELECT gen_random_uuid(), m.user_id, 'vault_reached', v.id, '{REACHED_DUE_AT}'::timestamptz
         FROM vaults v JOIN vault_members m ON m.vault_id = v.id
         WHERE v.id = $1
           AND (SELECT {NET} FROM vault_deposits d WHERE d.vault_id = v.id) >= v.target_amount
         ON CONFLICT (user_id, kind, ref_id, due_at) DO NOTHING"
    );
    sqlx::query(sqlx::AssertSqlSafe(sql))
        .bind(vault_id)
        .execute(&mut *tx)
        .await?;
    Ok(())
}

/// `{nama} setor Rp {nominal} ke {brankas}` (VLT-030).
pub fn compose_deposit(author: &str, amount: i64, vault: &str, vault_id: Uuid) -> Push {
    Push {
        title: "Setoran baru".into(),
        body: format!("{author} setor Rp {} ke {vault}", format_rupiah(amount)),
        route: Some(format!("/vaults/{vault_id}")),
    }
}

/// `Target {brankas} tercapai!` (VLT-031).
pub fn compose_reached(vault: &str, vault_id: Uuid, total: i64, target: i64) -> Push {
    Push {
        title: format!("Target {vault} tercapai!"),
        body: format!(
            "Terkumpul Rp {} dari target Rp {}.",
            format_rupiah(total),
            format_rupiah(target)
        ),
        route: Some(format!("/vaults/{vault_id}")),
    }
}

#[derive(sqlx::FromRow)]
struct DepositRow {
    amount: i64,
    vault_id: Uuid,
    vault_name: String,
    archived: bool,
    author: Option<String>,
    reversed: bool,
    still_member: bool,
}

/// Skip bila setoran sudah dibatalkan, pembuatnya sudah terhapus, brankas diarsipkan, atau
/// penerima sudah bukan anggota: pesan itu tidak lagi benar atau tidak lagi miliknya.
pub async fn render_deposit(db: PgPool, reminder: Reminder) -> AppResult<Render> {
    let row: Option<DepositRow> = sqlx::query_as(
        "SELECT d.amount, v.id AS vault_id, v.name AS vault_name,
                (v.archived_at IS NOT NULL) AS archived, u.display_name AS author,
                EXISTS (SELECT 1 FROM vault_deposits r WHERE r.reverses_id = d.id) AS reversed,
                EXISTS (SELECT 1 FROM vault_members m
                        WHERE m.vault_id = v.id AND m.user_id = $2) AS still_member
         FROM vault_deposits d JOIN vaults v ON v.id = d.vault_id
         LEFT JOIN users u ON u.id = d.user_id
         WHERE d.id = $1 AND d.kind = 'deposit'",
    )
    .bind(reminder.ref_id)
    .bind(reminder.user_id)
    .fetch_optional(&db)
    .await?;
    Ok(match row {
        Some(r) if !r.archived && !r.reversed && r.still_member && r.author.is_some() => {
            Render::Send(compose_deposit(
                r.author.as_deref().unwrap_or_default(),
                r.amount,
                &r.vault_name,
                r.vault_id,
            ))
        }
        _ => Render::Skip,
    })
}

#[derive(sqlx::FromRow)]
struct ReachedRow {
    name: String,
    target_amount: i64,
    total: i64,
    archived: bool,
    still_member: bool,
}

pub async fn render_reached(db: PgPool, reminder: Reminder) -> AppResult<Render> {
    let sql = format!(
        "SELECT v.name, v.target_amount, v.archived_at IS NOT NULL AS archived,
                (SELECT {NET} FROM vault_deposits d WHERE d.vault_id = v.id) AS total,
                EXISTS (SELECT 1 FROM vault_members m
                        WHERE m.vault_id = v.id AND m.user_id = $2) AS still_member
         FROM vaults v WHERE v.id = $1"
    );
    let row: Option<ReachedRow> = sqlx::query_as(sqlx::AssertSqlSafe(sql))
        .bind(reminder.ref_id)
        .bind(reminder.user_id)
        .fetch_optional(&db)
        .await?;
    Ok(match row {
        Some(r) if !r.archived && r.still_member => Render::Send(compose_reached(
            &r.name,
            reminder.ref_id,
            r.total,
            r.target_amount,
        )),
        _ => Render::Skip,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn vlt_030_body_matches_the_spec_sentence() {
        let id = Uuid::nil();
        let p = compose_deposit("Nadia", 250_000, "Liburan Bali", id);
        assert_eq!(p.body, "Nadia setor Rp 250.000 ke Liburan Bali");
        assert_eq!(p.route, Some(format!("/vaults/{id}")));
    }

    #[test]
    fn vlt_031_title_matches_the_spec_sentence() {
        let p = compose_reached("Liburan Bali", Uuid::nil(), 5_100_000, 5_000_000);
        assert_eq!(p.title, "Target Liburan Bali tercapai!");
        assert_eq!(p.body, "Terkumpul Rp 5.100.000 dari target Rp 5.000.000.");
    }
}
