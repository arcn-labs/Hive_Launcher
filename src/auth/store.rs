// SPDX-License-Identifier: GPL-3.0-or-later
//! Credentials storage and persistence for Minecraft accounts.

use std::collections::HashMap;
use std::path::PathBuf;
use uuid::Uuid;

use super::data::{AccountKind, MinecraftAccount};
use super::error::AuthResult;
use super::offline::{offline_account, validate_offline_username};

#[derive(Debug, serde::Serialize, serde::Deserialize, Default, Clone)]
pub struct CredentialsStore {
    pub users: HashMap<Uuid, MinecraftAccount>,
    pub default_user: Option<Uuid>,
}

impl CredentialsStore {
    pub fn auth_file_path() -> PathBuf {
        dirs::data_dir()
            .unwrap_or_else(|| PathBuf::from("."))
            .join("nectar")
            .join("accounts.json")
    }

    /// Loads accounts from disk, returning an empty store if the file does not exist or is invalid.
    pub async fn load() -> AuthResult<Self> {
        let path = Self::auth_file_path();
        if !path.exists() {
            return Ok(Self::default());
        }

        match tokio::fs::read_to_string(&path).await {
            Ok(content) => match serde_json::from_str(&content) {
                Ok(store) => Ok(store),
                Err(err) => {
                    tracing::warn!("failed to parse accounts.json: {err}");
                    Ok(Self::default())
                }
            },
            Err(err) => {
                tracing::warn!("failed to read accounts.json: {err}");
                Ok(Self::default())
            }
        }
    }

    /// Saves credentials store atomically to disk.
    pub async fn save(&self) -> AuthResult<()> {
        let path = Self::auth_file_path();
        if let Some(parent) = path.parent() {
            let _ = tokio::fs::create_dir_all(parent).await;
        }

        let json = serde_json::to_string_pretty(self)?;
        let temp_path = path.with_extension("tmp");
        tokio::fs::write(&temp_path, &json).await?;
        tokio::fs::rename(&temp_path, &path).await?;
        Ok(())
    }

    pub fn has_microsoft_account(&self) -> bool {
        self.users
            .values()
            .any(|account| account.kind == AccountKind::Microsoft)
    }

    pub fn list_accounts(&self) -> Vec<MinecraftAccount> {
        let mut list: Vec<MinecraftAccount> = self.users.values().cloned().collect();
        // Sort with default user first, then by username
        let default_id = self.default_user;
        list.sort_by(|a, b| {
            if Some(a.id) == default_id {
                std::cmp::Ordering::Less
            } else if Some(b.id) == default_id {
                std::cmp::Ordering::Greater
            } else {
                a.username.to_lowercase().cmp(&b.username.to_lowercase())
            }
        });
        list
    }

    pub fn get_account(&self, id: Uuid) -> Option<&MinecraftAccount> {
        self.users.get(&id)
    }

    pub fn default_account(&self) -> Option<MinecraftAccount> {
        self.default_user
            .and_then(|id| self.users.get(&id))
            .cloned()
            .or_else(|| self.users.values().next().cloned())
    }

    pub async fn set_default_account(&mut self, id: Option<Uuid>) -> AuthResult<()> {
        self.default_user = id;
        self.save().await
    }

    pub async fn commit_account(&mut self, account: MinecraftAccount) -> AuthResult<MinecraftAccount> {
        let id = account.id;
        self.users.insert(id, account.clone());

        if self.default_user.is_none() {
            self.default_user = Some(id);
        }

        self.save().await?;
        tracing::info!(username = %account.username, "committed account to credentials store");
        Ok(account)
    }

    pub async fn add_offline_account(&mut self, username: String) -> AuthResult<MinecraftAccount> {
        validate_offline_username(&username)?;

        // If an account with this username already exists, return or update it
        let account = offline_account(username);
        self.commit_account(account).await
    }

    pub async fn remove_account(&mut self, id: Uuid) -> AuthResult<Option<MinecraftAccount>> {
        let removed = self.users.remove(&id);
        if self.default_user == Some(id) {
            self.default_user = self.users.keys().next().copied();
        }
        self.save().await?;
        Ok(removed)
    }
}
