//! AUTH-013 + loop outbox reminder (ADR-0004), dengan server FCM palsu lokal.
//! Perilaku server palsu ditentukan awalan token perangkat:
//! `dead-` → 404 UNREGISTERED, `flaky-` → 503, `bad-` → 400 INVALID_ARGUMENT, lainnya → 200.

mod common;

use std::time::Duration;

use common::fake_fcm::fake_fcm;
use sqlx::PgPool;
use stashly_api::{
    error::AppResult,
    notify::{MAX_ATTEMPTS, Push, Reminder, Render, Stats, run_once},
};
use uuid::Uuid;

/// Renderer test: `subscription_due` → kirim, `vault_deposit` → skip, `vault_reached` → belum didukung.
async fn render(_db: PgPool, r: Reminder) -> AppResult<Render> {
    Ok(match r.kind.as_str() {
        "subscription_due" => Render::Send(Push {
            title: "H-3: Netflix akan terpotong".into(),
            body: format!("ref {}", r.ref_id),
            route: Some("/radar".into()),
        }),
        "vault_deposit" => Render::Skip,
        _ => Render::Unsupported,
    })
}

async fn user(db: &PgPool, name: &str, tokens: &[&str]) -> Uuid {
    let id = Uuid::now_v7();
    sqlx::query("INSERT INTO users (id, firebase_uid, display_name) VALUES ($1, $2, $3)")
        .bind(id)
        .bind(format!("uid-{name}"))
        .bind(name)
        .execute(db)
        .await
        .unwrap();
    for t in tokens {
        sqlx::query(
            "INSERT INTO devices (id, user_id, fcm_token, platform) VALUES ($1, $2, $3, 'android')",
        )
        .bind(Uuid::now_v7())
        .bind(id)
        .bind(t)
        .execute(db)
        .await
        .unwrap();
    }
    id
}

/// Reminder yang jatuh tempo `offset_mins` menit dari sekarang (negatif = sudah lewat).
async fn reminder(db: &PgPool, user_id: Uuid, kind: &str, offset_mins: i32) -> Uuid {
    let id = Uuid::now_v7();
    sqlx::query(
        "INSERT INTO reminders (id, user_id, kind, ref_id, due_at)
         VALUES ($1, $2, $3, $4, now() + make_interval(mins => $5))",
    )
    .bind(id)
    .bind(user_id)
    .bind(kind)
    .bind(Uuid::now_v7())
    .bind(offset_mins)
    .execute(db)
    .await
    .unwrap();
    id
}

/// (sent_at terisi?, outcome, attempts)
async fn state_of(db: &PgPool, id: Uuid) -> (bool, Option<String>, i16) {
    sqlx::query_as("SELECT sent_at IS NOT NULL, outcome, attempts FROM reminders WHERE id = $1")
        .bind(id)
        .fetch_one(db)
        .await
        .unwrap()
}

async fn device_count(db: &PgPool, token: &str) -> i64 {
    sqlx::query_scalar("SELECT count(*) FROM devices WHERE fcm_token = $1")
        .bind(token)
        .fetch_one(db)
        .await
        .unwrap()
}

#[sqlx::test]
async fn due_reminder_is_sent_to_every_device_once(db: PgPool) {
    let (fake, fcm) = fake_fcm(Duration::ZERO).await;
    let raka = user(&db, "Raka", &["hp-raka-1", "hp-raka-2"]).await;
    let due = reminder(&db, raka, "subscription_due", -1).await;
    let later = reminder(&db, raka, "subscription_due", 60).await;

    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            sent: 1,
            ..Default::default()
        }
    );
    assert_eq!(fake.tokens(), ["hp-raka-1", "hp-raka-2"]);

    let msg = &fake.calls()[0]["message"];
    assert_eq!(msg["notification"]["title"], "H-3: Netflix akan terpotong");
    assert_eq!(msg["data"]["route"], "/radar");
    assert_eq!(msg["android"]["priority"], "high");

    assert_eq!(state_of(&db, due).await, (true, Some("sent".into()), 0));
    assert_eq!(
        state_of(&db, later).await,
        (false, None, 0),
        "belum jatuh tempo"
    );

    // Tick berikutnya tidak mengirim ulang.
    let again = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(again, Stats::default());
    assert_eq!(fake.calls().len(), 2);
}

#[sqlx::test]
async fn auth_013_unregistered_token_is_deleted_others_still_delivered(db: PgPool) {
    let (fake, fcm) = fake_fcm(Duration::ZERO).await;
    let raka = user(&db, "Raka", &["dead-hp-lama", "hp-baru"]).await;
    let id = reminder(&db, raka, "subscription_due", -1).await;

    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(stats.sent, 1);
    assert_eq!(stats.tokens_removed, 1);
    assert_eq!(fake.calls().len(), 2);
    assert_eq!(device_count(&db, "dead-hp-lama").await, 0);
    assert_eq!(device_count(&db, "hp-baru").await, 1);
    assert_eq!(state_of(&db, id).await.1.as_deref(), Some("sent"));
}

#[sqlx::test]
async fn auth_013_only_dead_tokens_means_skipped(db: PgPool) {
    let (_, fcm) = fake_fcm(Duration::ZERO).await;
    let raka = user(&db, "Raka", &["dead-satu", "dead-dua"]).await;
    let id = reminder(&db, raka, "subscription_due", -1).await;

    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!((stats.skipped, stats.tokens_removed), (1, 2));
    assert_eq!(state_of(&db, id).await, (true, Some("skipped".into()), 0));
}

#[sqlx::test]
async fn notifications_off_or_no_device_is_skipped_without_calling_fcm(db: PgPool) {
    let (fake, fcm) = fake_fcm(Duration::ZERO).await;
    let off = user(&db, "Sari", &["hp-sari"]).await;
    sqlx::query("UPDATE users SET notify_enabled = false WHERE id = $1")
        .bind(off)
        .execute(&db)
        .await
        .unwrap();
    let no_device = user(&db, "Bima", &[]).await;
    let a = reminder(&db, off, "subscription_due", -1).await;
    let b = reminder(&db, no_device, "subscription_due", -1).await;

    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(stats.skipped, 2);
    assert!(fake.calls().is_empty());
    assert_eq!(state_of(&db, a).await.1.as_deref(), Some("skipped"));
    assert_eq!(state_of(&db, b).await.1.as_deref(), Some("skipped"));
}

#[sqlx::test]
async fn renderer_skip_and_unsupported_kinds(db: PgPool) {
    let (fake, fcm) = fake_fcm(Duration::ZERO).await;
    let raka = user(&db, "Raka", &["hp-raka"]).await;
    let skip = reminder(&db, raka, "vault_deposit", -1).await;
    let later = reminder(&db, raka, "vault_reached", -1).await;

    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!((stats.skipped, stats.unsupported), (1, 1));
    assert!(fake.calls().is_empty());
    assert_eq!(state_of(&db, skip).await.1.as_deref(), Some("skipped"));
    assert_eq!(
        state_of(&db, later).await,
        (false, None, 0),
        "kind tanpa renderer tetap pending, tidak hilang"
    );
}

#[sqlx::test]
async fn transient_error_retries_then_fails_after_max_attempts(db: PgPool) {
    let (fake, fcm) = fake_fcm(Duration::ZERO).await;
    let raka = user(&db, "Raka", &["flaky-hp"]).await;
    let id = reminder(&db, raka, "subscription_due", -1).await;

    for attempt in 1..MAX_ATTEMPTS {
        let stats = run_once(&db, &fcm, render).await.unwrap();
        assert_eq!(stats.retried, 1, "percobaan {attempt}");
        assert_eq!(state_of(&db, id).await, (false, None, attempt));
    }
    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(stats.failed, 1);
    assert_eq!(
        state_of(&db, id).await,
        (true, Some("failed".into()), MAX_ATTEMPTS)
    );
    assert_eq!(fake.calls().len(), MAX_ATTEMPTS as usize);
    assert_eq!(
        device_count(&db, "flaky-hp").await,
        1,
        "error sementara tidak menghapus token"
    );
}

#[sqlx::test]
async fn invalid_token_is_not_deleted_and_not_retried(db: PgPool) {
    let (_, fcm) = fake_fcm(Duration::ZERO).await;
    let raka = user(&db, "Raka", &["bad-format"]).await;
    let id = reminder(&db, raka, "subscription_due", -1).await;

    run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(state_of(&db, id).await, (true, Some("skipped".into()), 0));
    assert_eq!(device_count(&db, "bad-format").await, 1);
}

#[sqlx::test]
async fn sub_022_two_parallel_workers_send_each_reminder_exactly_once(db: PgPool) {
    // Jeda kecil di server palsu memastikan kedua worker benar-benar tumpang tindih.
    let (fake, fcm) = fake_fcm(Duration::from_millis(20)).await;
    let raka = user(&db, "Raka", &["hp-raka"]).await;
    for _ in 0..30 {
        reminder(&db, raka, "subscription_due", -1).await;
    }

    let (a, b) = tokio::join!(run_once(&db, &fcm, render), run_once(&db, &fcm, render));
    let (a, b) = (a.unwrap(), b.unwrap());
    assert_eq!(a.sent + b.sent, 30);
    assert_eq!(fake.calls().len(), 30, "tidak ada push ganda");

    let pending: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders WHERE sent_at IS NULL")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(pending, 0);
}
