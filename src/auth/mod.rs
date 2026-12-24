// SPDX-License-Identifier: GPL-3.0-or-later
//! Authentication subsystem for Nectar (Dual Auth: Offline and Microsoft Online).

pub mod data;
pub mod error;
pub mod msa;
pub mod offline;
pub mod service;
pub mod skins;
pub mod store;

pub use data::{AccountKind, DeviceCodeLogin, MicrosoftLoginSession, MinecraftAccount};
pub use error::{AuthError, AuthResult, MinecraftAuthError, MinecraftAuthStep};
pub use offline::{offline_account, offline_uuid, validate_offline_username};
pub use service::AuthService;
pub use store::CredentialsStore;

use std::sync::OnceLock;
use tokio::runtime::Runtime;

static RUNTIME: OnceLock<Runtime> = OnceLock::new();
static AUTH_SERVICE: OnceLock<AuthService> = OnceLock::new();

/// Returns the shared background multi-threaded Tokio runtime.
pub fn runtime() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .thread_name("nectar-worker")
            .build()
            .expect("failed to start background tokio runtime")
    })
}

/// Returns the global authentication service instance.
pub fn global_auth_service() -> &'static AuthService {
    AUTH_SERVICE.get_or_init(|| {
        runtime().block_on(async {
            AuthService::load().await.unwrap_or_else(|e| {
                tracing::error!("failed to initialize auth service: {e}");
                panic!("failed to initialize auth service: {e}");
            })
        })
    })
}
