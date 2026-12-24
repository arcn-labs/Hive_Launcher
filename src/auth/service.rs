// SPDX-License-Identifier: GPL-3.0-or-later
//! Central authentication service orchestrating account operations and background polling.

use std::sync::Arc;
use reqwest::Client;
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;
use uuid::Uuid;

use super::data::{DeviceCodeLogin, MicrosoftLoginSession, MinecraftAccount};
use super::error::{AuthError, AuthResult, MinecraftAuthError};
use super::msa::{self, PendingBrowserLogin};
use super::store::CredentialsStore;

struct ActiveLoginSession {
    session: MicrosoftLoginSession,
    pending_browser: PendingBrowserLogin,
}

#[derive(Clone)]
pub struct AuthService {
    store: Arc<Mutex<CredentialsStore>>,
    http: Client,
    pending_login: Arc<Mutex<Option<ActiveLoginSession>>>,
    cancel_token: Arc<Mutex<Option<CancellationToken>>>,
}

impl AuthService {
    pub async fn load() -> AuthResult<Self> {
        let store = CredentialsStore::load().await?;
        let http = Client::builder()
            .timeout(std::time::Duration::from_secs(30))
            .build()
            .map_err(AuthError::Request)?;

        Ok(Self {
            store: Arc::new(Mutex::new(store)),
            http,
            pending_login: Arc::new(Mutex::new(None)),
            cancel_token: Arc::new(Mutex::new(None)),
        })
    }

    /// Adds a local offline Minecraft account.
    pub async fn add_offline_account(&self, username: String) -> AuthResult<MinecraftAccount> {
        let mut store = self.store.lock().await;
        store.add_offline_account(username).await
    }

    /// Begins simultaneous Direct Browser OAuth (localhost loopback) and Device Code login.
    pub async fn begin_login(&self) -> AuthResult<MicrosoftLoginSession> {
        let (session, pending_browser) = msa::begin_dual_login(&self.http).await?;

        let cancel = CancellationToken::new();
        *self.cancel_token.lock().await = Some(cancel);
        *self.pending_login.lock().await = Some(ActiveLoginSession {
            session: session.clone(),
            pending_browser,
        });

        Ok(session)
    }

    /// Waits for either direct browser redirect or device code authorization to complete.
    pub async fn finish_login(
        &self,
        on_progress: impl Fn(&str, u64, u64) + Send + Sync + 'static,
    ) -> AuthResult<MinecraftAccount> {
        let active = {
            let mut pending = self.pending_login.lock().await;
            pending.take().ok_or(AuthError::Minecraft(
                MinecraftAuthError::DeviceAuthorizationFailed {
                    error: "No pending authentication flow".into(),
                },
            ))?
        };

        let cancel = {
            let token = self.cancel_token.lock().await;
            token.clone().unwrap_or_default()
        };

        let client = self.http.clone();
        let flow = async move {
            msa::finish_dual_login(
                &client,
                &active.pending_browser,
                &active.session.device,
                on_progress,
            )
            .await
        };

        let account_res = tokio::select! {
            biased;
            () = cancel.cancelled() => Err(AuthError::LoginCancelled),
            res = flow => res.map_err(AuthError::from),
        };

        *self.pending_login.lock().await = None;
        *self.cancel_token.lock().await = None;

        let account = account_res?;
        let mut store = self.store.lock().await;
        store.commit_account(account).await
    }

    /// Cancels any active pending login flow.
    pub async fn cancel_login(&self) {
        if let Some(token) = self.cancel_token.lock().await.take() {
            token.cancel();
        }
        *self.pending_login.lock().await = None;
    }

    /// Legacy / convenience alias for device-only begin.
    pub async fn begin_device_login(&self) -> AuthResult<DeviceCodeLogin> {
        let session = self.begin_login().await?;
        Ok(session.device)
    }

    /// Legacy / convenience alias for device-only finish.
    pub async fn finish_device_login(
        &self,
        on_progress: impl Fn(&str, u64, u64) + Send + Sync + 'static,
    ) -> AuthResult<MinecraftAccount> {
        self.finish_login(on_progress).await
    }

    /// Legacy / convenience alias for device cancel.
    pub async fn cancel_device_login(&self) {
        self.cancel_login().await;
    }

    /// Lists all registered Minecraft accounts.
    pub async fn list_accounts(&self) -> Vec<MinecraftAccount> {
        self.store.lock().await.list_accounts()
    }

    /// Returns the currently active default account if any.
    pub async fn default_account(&self) -> Option<MinecraftAccount> {
        self.store.lock().await.default_account()
    }

    /// Sets the active default account.
    pub async fn set_default_account(&self, id: Option<Uuid>) -> AuthResult<()> {
        self.store.lock().await.set_default_account(id).await
    }

    /// Removes an account by ID.
    pub async fn remove_account(&self, id: Uuid) -> AuthResult<Option<MinecraftAccount>> {
        self.store.lock().await.remove_account(id).await
    }

    /// Refreshes an existing Microsoft account's session tokens.
    pub async fn refresh_account(&self, id: Uuid) -> AuthResult<MinecraftAccount> {
        let account = {
            let store = self.store.lock().await;
            store
                .get_account(id)
                .cloned()
                .ok_or(AuthError::AccountNotFound(id))?
        };

        if !account.is_microsoft() {
            return Ok(account);
        }

        let refreshed = msa::refresh_microsoft_account(&self.http, &account).await?;
        let mut store = self.store.lock().await;
        store.commit_account(refreshed).await
    }

    /// Returns a fresh Microsoft account token if expired (or unchanged for offline accounts).
    /// Checks credentials store cleanly to avoid duplicate concurrent refreshes (HTTP 429).
    pub async fn ensure_fresh_account(&self, account: MinecraftAccount) -> MinecraftAccount {
        if !account.is_microsoft() {
            return account;
        }
        // Re-check latest stored token in case another task just refreshed it
        let latest = {
            let store = self.store.lock().await;
            store.get_account(account.id).cloned().unwrap_or(account)
        };
        if !latest.is_expired() {
            return latest;
        }
        static REFRESH_LOCK: std::sync::OnceLock<Mutex<()>> = std::sync::OnceLock::new();
        let _guard = REFRESH_LOCK.get_or_init(|| Mutex::new(())).lock().await;
        // Double-check after acquiring lock
        let recheck = {
            let store = self.store.lock().await;
            store.get_account(latest.id).cloned().unwrap_or(latest)
        };
        if !recheck.is_expired() {
            return recheck;
        }
        match self.refresh_account(recheck.id).await {
            Ok(fresh) => {
                tracing::info!("Auto-refreshed Microsoft token for '{}'", fresh.username);
                fresh
            }
            Err(err) => {
                tracing::warn!(
                    "Failed to auto-refresh Microsoft token for '{}': {err}",
                    recheck.username
                );
                recheck
            }
        }
    }
}
