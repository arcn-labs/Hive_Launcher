// SPDX-License-Identifier: GPL-3.0-or-later
//! Zero-dependency Discord Rich Presence over local IPC (OneClient-style).
//! - Linux/macOS: `$XDG_RUNTIME_DIR/discord-ipc-0..9` (fallback `/tmp/discord-ipc-0..9`)
//! - Windows: `\\.\pipe\discord-ipc-0..9`
//!
//! Keeps a single lightweight worker thread holding the IPC socket open so Discord
//! keeps displaying your status continuously (just like OneClient).
//! Set your Discord Application ID via `HIVE_DISCORD_CLIENT_ID` env var or replace
//! `DEFAULT_DISCORD_CLIENT_ID`, and upload your logo asset as `hive_logo`.

use serde_json::{json, Value};
use std::io::{Read, Write};
use std::sync::mpsc::{self, Sender};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

/// Replace with your Discord Developer Portal Application ID (asset key: `hive_logo`).
pub const DEFAULT_DISCORD_CLIENT_ID: &str = "1340000000000000000";

const OP_HANDSHAKE: u32 = 0;
const OP_FRAME: u32 = 1;

#[derive(Debug, Clone)]
pub enum PresenceState {
    Idle,
    Playing {
        instance_name: String,
        mc_version: String,
        loader: String,
        started_at: u64,
    },
}

enum RpcCmd {
    SetEnabled(bool),
    SetState(PresenceState),
}

static RPC_TX: OnceLock<Mutex<Sender<RpcCmd>>> = OnceLock::new();

fn now_unix() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn client_id() -> String {
    std::env::var("HIVE_DISCORD_CLIENT_ID")
        .ok()
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| DEFAULT_DISCORD_CLIENT_ID.to_string())
}

fn write_packet(stream: &mut impl Write, opcode: u32, payload: &Value) -> std::io::Result<()> {
    let body = serde_json::to_vec(payload)
        .map_err(|e| std::io::Error::new(std::io::ErrorKind::InvalidData, e))?;
    let mut header = [0u8; 8];
    header[..4].copy_from_slice(&opcode.to_le_bytes());
    header[4..8].copy_from_slice(&(body.len() as u32).to_le_bytes());
    stream.write_all(&header)?;
    stream.write_all(&body)?;
    stream.flush()
}

fn read_packet(stream: &mut impl Read) -> std::io::Result<()> {
    let mut header = [0u8; 8];
    stream.read_exact(&mut header)?;
    let len = u32::from_le_bytes([header[4], header[5], header[6], header[7]]) as usize;
    if len > 0 && len < 1024 * 1024 {
        let mut buf = vec![0u8; len];
        let _ = stream.read_exact(&mut buf);
    }
    Ok(())
}

#[cfg(unix)]
type IpcStream = std::os::unix::net::UnixStream;
#[cfg(windows)]
type IpcStream = std::fs::File;

#[cfg(unix)]
fn connect_discord() -> Option<IpcStream> {
    use std::os::unix::net::UnixStream;
    let mut bases = Vec::new();
    for var in ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"] {
        if let Ok(v) = std::env::var(var) {
            if !v.is_empty() {
                bases.push(v);
            }
        }
    }
    bases.push("/tmp".to_string());
    for base in bases {
        let b = base.trim_end_matches('/');
        for i in 0..10 {
            let path = format!("{b}/discord-ipc-{i}");
            if let Ok(stream) = UnixStream::connect(&path) {
                let _ = stream.set_read_timeout(Some(Duration::from_millis(800)));
                let _ = stream.set_write_timeout(Some(Duration::from_millis(800)));
                return Some(stream);
            }
        }
    }
    None
}

#[cfg(windows)]
fn connect_discord() -> Option<IpcStream> {
    use std::fs::OpenOptions;
    for i in 0..10 {
        let path = format!(r"\\.\pipe\discord-ipc-{i}");
        if let Ok(file) = OpenOptions::new().read(true).write(true).open(&path) {
            return Some(file);
        }
    }
    None
}

fn build_activity_payload(state: &PresenceState, idle_since: u64, enabled: bool) -> Value {
    let pid = std::process::id();
    let nonce = format!("hive-{}", now_unix());
    if !enabled {
        return json!({
            "cmd": "SET_ACTIVITY",
            "args": { "pid": pid, "activity": Value::Null },
            "nonce": nonce
        });
    }
    let (details, state_text, start_ts) = match state {
        PresenceState::Idle => (
            "Idle".to_string(),
            "In the launcher".to_string(),
            idle_since,
        ),
        PresenceState::Playing {
            instance_name,
            mc_version,
            loader,
            started_at,
        } => (
            "Playing Minecraft".to_string(),
            format!("{instance_name} ({mc_version} • {loader})"),
            *started_at,
        ),
    };
    json!({
        "cmd": "SET_ACTIVITY",
        "args": {
            "pid": pid,
            "activity": {
                "details": details,
                "state": state_text,
                "timestamps": { "start": start_ts },
                "assets": {
                    "large_image": "hive_logo",
                    "large_text": "Hive Launcher"
                }
            }
        },
        "nonce": nonce
    })
}

fn ensure_worker() -> &'static Mutex<Sender<RpcCmd>> {
    RPC_TX.get_or_init(|| {
        let (tx, rx) = mpsc::channel::<RpcCmd>();
        let initial_enabled = crate::bridge::prefs::load_persisted_prefs().discord_rpc;

        std::thread::Builder::new()
            .name("hive-discord-rpc".to_string())
            .spawn(move || {
                let mut enabled = initial_enabled;
                let mut state = PresenceState::Idle;
                let mut idle_since = now_unix();
                let mut stream: Option<IpcStream> = None;

                let send_update = |s: &mut Option<IpcStream>, en: bool, st: &PresenceState, since: u64| {
                    if s.is_none() {
                        if !en {
                            return;
                        }
                        if let Some(mut conn) = connect_discord() {
                            let handshake = json!({ "v": 1, "client_id": client_id() });
                            if write_packet(&mut conn, OP_HANDSHAKE, &handshake).is_ok() {
                                let _ = read_packet(&mut conn);
                                *s = Some(conn);
                            }
                        }
                    }
                    if let Some(conn) = s.as_mut() {
                        let payload = build_activity_payload(st, since, en);
                        if write_packet(conn, OP_FRAME, &payload).is_err() {
                            *s = None;
                        } else {
                            let _ = read_packet(conn);
                        }
                        if !en {
                            *s = None;
                        }
                    }
                };

                // Initial push
                send_update(&mut stream, enabled, &state, idle_since);

                loop {
                    match rx.recv_timeout(Duration::from_secs(15)) {
                        Ok(RpcCmd::SetEnabled(en)) => {
                            enabled = en;
                            send_update(&mut stream, enabled, &state, idle_since);
                        }
                        Ok(RpcCmd::SetState(st)) => {
                            if matches!(st, PresenceState::Idle) {
                                idle_since = now_unix();
                            }
                            state = st;
                            send_update(&mut stream, enabled, &state, idle_since);
                        }
                        Err(mpsc::RecvTimeoutError::Timeout) => {
                            if enabled && stream.is_none() {
                                send_update(&mut stream, enabled, &state, idle_since);
                            }
                        }
                        Err(mpsc::RecvTimeoutError::Disconnected) => break,
                    }
                }
            })
            .expect("spawn discord rpc thread");

        Mutex::new(tx)
    })
}

/// Initialize Discord RPC on launcher startup (respects saved `discord_rpc` preference).
pub fn init() {
    let _ = ensure_worker();
}

/// Enable or disable Discord Rich Presence live.
pub fn set_enabled(enabled: bool) {
    if let Ok(tx) = ensure_worker().lock() {
        let _ = tx.send(RpcCmd::SetEnabled(enabled));
    }
}

/// Switch presence to Idle ("In the launcher").
pub fn set_idle() {
    if let Ok(tx) = ensure_worker().lock() {
        let _ = tx.send(RpcCmd::SetState(PresenceState::Idle));
    }
}

/// Switch presence to Playing a specific Minecraft instance.
pub fn set_playing(instance_name: &str, mc_version: &str, loader: &str) {
    if let Ok(tx) = ensure_worker().lock() {
        let _ = tx.send(RpcCmd::SetState(PresenceState::Playing {
            instance_name: instance_name.to_string(),
            mc_version: mc_version.to_string(),
            loader: loader.to_string(),
            started_at: now_unix(),
        }));
    }
}
