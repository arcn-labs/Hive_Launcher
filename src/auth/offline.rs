// SPDX-License-Identifier: GPL-3.0-or-later
//! Offline Minecraft accounts generator and username validation.

use chrono::{Duration, Utc};
use md5::{Digest, Md5};
use uuid::Uuid;

use super::data::{AccountKind, MinecraftAccount};
use super::error::{AuthError, AuthResult};

/// Generates an RFC 4122 v3 MD5 UUID for an offline player username ("OfflinePlayer:<name>").
/// This matches official Mojang server and client offline UUID generation exactly.
pub fn offline_uuid(username: &str) -> Uuid {
    let mut hasher = Md5::new();
    hasher.update(format!("OfflinePlayer:{username}").as_bytes());
    let digest = hasher.finalize();

    let mut bytes = [0u8; 16];
    bytes.copy_from_slice(&digest);
    bytes[6] = (bytes[6] & 0x0f) | 0x30; // version 3
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant RFC 4122
    Uuid::from_bytes(bytes)
}

/// Validates standard Minecraft usernames: 3-16 characters, alphanumeric and underscore.
pub fn validate_offline_username(username: &str) -> AuthResult<()> {
    let len = username.chars().count();
    if !(3..=16).contains(&len) {
        return Err(AuthError::InvalidOfflineUsername {
            reason: "username must be between 3 and 16 characters".into(),
        });
    }

    if !username.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') {
        return Err(AuthError::InvalidOfflineUsername {
            reason: "username may only contain letters, numbers, and underscores".into(),
        });
    }

    Ok(())
}

/// Creates a new offline `MinecraftAccount`.
pub fn offline_account(username: String) -> MinecraftAccount {
    let id = offline_uuid(&username);
    let skin_url = format!("https://minotar.net/avatar/{username}/64.png");
    MinecraftAccount {
        id,
        username,
        access_token: "0".to_string(),
        refresh_token: String::new(),
        expires: Utc::now() + Duration::days(3650),
        kind: AccountKind::Offline,
        skin_url: Some(skin_url),
        signed_out: false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_offline_uuid_deterministic() {
        let uuid1 = offline_uuid("Steve");
        let uuid2 = offline_uuid("Steve");
        assert_eq!(uuid1, uuid2);
        assert_eq!(uuid1.get_version_num(), 3);
    }

    #[test]
    fn test_username_validation() {
        assert!(validate_offline_username("Steve").is_ok());
        assert!(validate_offline_username("Player_123").is_ok());
        assert!(validate_offline_username("ab").is_err());
        assert!(validate_offline_username("this_name_is_way_too_long_for_minecraft").is_err());
        assert!(validate_offline_username("user name").is_err());
        assert!(validate_offline_username("user!").is_err());
    }
}
