// SPDX-License-Identifier: GPL-3.0-or-later
//! Instance Management, Minecraft Version Manifests, and Custom Icon Generation.

pub mod data;
pub mod icon;
pub mod importer;
pub mod java;
pub mod launch;
pub mod service;
pub mod version;

use std::path::PathBuf;
use std::sync::OnceLock;

pub use data::{CreateInstanceParams, InstanceData, LoaderType};
pub use icon::{IconBackground, IconConfig, ALL_SYMBOLS, PRESET_GRADIENTS, PRESET_SOLIDS};
pub use service::InstanceService;
pub use version::VersionService;

static INSTANCE_SERVICE: OnceLock<InstanceService> = OnceLock::new();

/// Returns the default instances directory: `~/.local/share/nectar/instances`
pub fn default_instances_dir() -> PathBuf {
    if let Some(data_dir) = dirs::data_dir() {
        data_dir.join("nectar").join("instances")
    } else {
        PathBuf::from("instances")
    }
}

/// Returns the cache directory for manifests: `~/.cache/nectar`
pub fn default_cache_dir() -> PathBuf {
    if let Some(cache_dir) = dirs::cache_dir() {
        cache_dir.join("nectar")
    } else {
        PathBuf::from("cache")
    }
}

/// Initializes the global instance service with configured directories.
pub fn init_instance_service(instances_dir: Option<PathBuf>) -> &'static InstanceService {
    INSTANCE_SERVICE.get_or_init(|| {
        let dir = instances_dir.unwrap_or_else(default_instances_dir);
        let cache = default_cache_dir();
        InstanceService::new(dir, cache)
    })
}

/// Returns the shared global instance service.
pub fn global_instance_service() -> &'static InstanceService {
    INSTANCE_SERVICE.get_or_init(|| {
        InstanceService::new(default_instances_dir(), default_cache_dir())
    })
}
