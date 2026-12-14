//! Spesifikasi OpenAPI yang dihasilkan dari kode (utoipa).
//! Endpoint baru WAJIB didaftarkan di `paths(...)` di bawah.

use utoipa::{
    Modify, OpenApi,
    openapi::security::{HttpAuthScheme, HttpBuilder, SecurityScheme},
};

#[derive(OpenApi)]
#[openapi(
    info(title = "Stashly API", version = "0.1.0"),
    servers((url = "https://api.stashly.id/v1"), (url = "http://localhost:8080/v1")),
    paths(
        crate::health::healthz,
        crate::me::get_me,
        crate::me::update_me,
        crate::account::delete_me,
        crate::goals::list_goals,
        crate::goals::create_goal,
        crate::goals::get_goal,
        crate::goals::update_goal,
        crate::goals::archive_goal,
        crate::goals::entries::list_entries,
        crate::goals::entries::create_entry,
        crate::subscriptions::list_subscriptions,
        crate::subscriptions::create_subscription,
        crate::subscriptions::update_subscription,
        crate::subscriptions::archive_subscription,
        crate::goals::entries::reverse_entry,
        crate::vaults::list_vaults,
        crate::vaults::create_vault,
        crate::vaults::join_vault,
        crate::vaults::get_vault,
        crate::vaults::regenerate_invite_code,
        crate::vaults::leave_vault,
        crate::vaults::archive_vault,
        crate::vaults::entries::list_entries,
        crate::vaults::entries::create_entry,
        crate::vaults::entries::reverse_entry,
        crate::family_plans::list_plans,
        crate::family_plans::create_plan,
        crate::family_plans::get_plan,
        crate::family_plans::update_plan,
        crate::family_plans::delete_plan,
        crate::family_plans::members::add_member,
        crate::family_plans::members::rename_member,
        crate::family_plans::members::remove_member,
        crate::family_plans::payments::set_payment_status,
        crate::dashboard::get_dashboard,
        crate::devices::register_device,
        crate::devices::unregister_device
    ),
    components(schemas(
        crate::error::ErrorBody,
        crate::health::Health,
        crate::me::Me,
        crate::me::MeUpdate,
        crate::devices::DeviceRegister,
        crate::devices::Platform,
        crate::account::DeleteMe,
        crate::account::Confirm,
        crate::goals::Goal,
        crate::goals::GoalInput,
        crate::goals::GoalPatch,
        crate::goals::entries::EntryInput,
        crate::goals::entries::LedgerEntry,
        crate::goals::entries::LedgerPage,
        crate::subscriptions::Subscription,
        crate::subscriptions::SubscriptionList,
        crate::subscriptions::SubscriptionInput,
        crate::subscriptions::SubscriptionPatch,
        crate::subscriptions::CycleDoc,
        crate::family_plans::members::MemberName,
        crate::family_plans::payments::PaymentInput,
        crate::dashboard::Dashboard,
        crate::error::ErrorCode,
        crate::goals::entries::EntryKindDoc,
        crate::dashboard::DashboardPlan,
        crate::family_plans::FamilyPlanInput,
        crate::family_plans::FamilyPlanPatch,
        crate::family_plans::FamilyPlan,
        crate::family_plans::FamilyPlanMember,
        crate::family_plans::PaymentStatus,
        crate::vaults::VaultInput,
        crate::vaults::entries::VaultEntryInput,
        crate::vaults::JoinInput,
        crate::vaults::InviteCode,
        crate::vaults::Avatar,
        crate::vaults::VaultSummary,
        crate::vaults::VaultMember,
        crate::vaults::VaultDetail,
        crate::vaults::RoleDoc,
        crate::goals::service::Simulation,
        crate::goals::service::SimState,
        crate::style::Accent,
        crate::style::Shape
    )),
    modifiers(&FirebaseAuth),
    // Semua endpoint butuh token, kecuali yang menulis `security(())` sendiri (mis. /healthz).
    security(("firebase" = [])),
    tags((name = "system"), (name = "me"), (name = "goals"), (name = "subscriptions"), (name = "vaults"), (name = "family-plans"), (name = "dashboard"))
)]
pub struct ApiDoc;

/// Skema keamanan `firebase`: header `Authorization: Bearer <ID token>` (ADR-0002).
struct FirebaseAuth;

impl Modify for FirebaseAuth {
    fn modify(&self, openapi: &mut utoipa::openapi::OpenApi) {
        openapi
            .components
            .get_or_insert_default()
            .add_security_scheme(
                "firebase",
                SecurityScheme::Http(
                    HttpBuilder::new()
                        .scheme(HttpAuthScheme::Bearer)
                        .bearer_format("Firebase ID token (JWT RS256)")
                        .build(),
                ),
            );
    }
}
