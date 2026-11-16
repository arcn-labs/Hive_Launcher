// SPDX-License-Identifier: GPL-3.0-or-later
//! Central authentication service orchestrating account operations and background polling.

use std::sync::Arc;
use reqwest::Client;
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;
use uuid::Uuid;

use super::data::{DeviceCodeLogin, MinecraftAccount};
use super::error::{AuthError, AuthResult, MinecraftAuthError};
use super::msa;
use super::store::CredentialsStore;

#[derive(Clone)]
pub struct AuthService {
    store: Arc<Mutex<CredentialsStore>>,
    http: Client,
    pending_device_login: Arc<Mutex<Option<DeviceCodeLogin>>>,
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
            pending_device_login: Arc::new(Mutex::new(None)),
            cancel_token: Arc::new(Mutex::new(None)),
        })
    }

    /// Adds a local offline Minecraft account.
    pub async fn add_offline_account(&self, username: String) -> AuthResult<MinecraftAccount> {
        let mut store = self.store.lock().await;
        store.add_offline_account(username).await
    }

    /// Begins Microsoft Device Code authentication.
    pub async fn begin_device_login(&self) -> AuthResult<DeviceCodeLogin> {
        let device = msa::begin_device_login(&self.http).await?;

        let cancel = CancellationToken::new();
        *self.cancel_token.lock().await = Some(cancel);
        *self.pending_device_login.lock().await = Some(device.clone());

        Ok(device)
    }

    /// Waits for the pending Microsoft Device Code authentication to complete.
    pub async fn finish_device_login(
        &self,
        on_progress: impl Fn(&str, u64, u64) + Send + Sync + 'static,
    ) -> AuthResult<MinecraftAccount> {
        let device = {
            let pending = self.pending_device_login.lock().await;
            pending.clone().ok_or(AuthError::Minecraft(
                MinecraftAuthError::DeviceAuthorizationFailed {
                    error: "No pending device authorization flow".into(),
                },
            ))?
        };

        let cancel = {
            let token = self.cancel_token.lock().await;
            token.clone().unwrap_or_default()
        };

        let client = self.http.clone();
        let flow = async move {
            msa::finish_device_login(&client, &device, on_progress).await
        };

        let account_res = tokio::select! {
            biased;
            () = cancel.cancelled() => Err(AuthError::LoginCancelled),
            res = flow => res.map_err(AuthError::from),
        };

        // Clean up pending login state
        *self.pending_device_login.lock().await = None;
        *self.cancel_token.lock().await = None;

        let account = account_res?;
        let mut store = self.store.lock().await;
        store.commit_account(account).await
    }

    /// Cancels any active pending device login.
    pub async fn cancel_device_login(&self) {
        if let Some(token) = self.cancel_token.lock().await.take() {
            token.cancel();
        }
        *self.pending_device_login.lock().await = None;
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
}
