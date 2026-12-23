use std::io::ErrorKind;
use std::path::PathBuf;
use std::process::{Command, Stdio};

use tauri::Manager;
use tauri_plugin_window_state::StateFlags;

/// Players that can take a stream the webview has no codec for, best first.
/// Absolute paths cover the usual installs; bare names are looked up on PATH.
fn external_players() -> Vec<(&'static str, PathBuf)> {
    let mut players = Vec::new();

    #[cfg(windows)]
    for root in ["ProgramFiles", "ProgramFiles(x86)"] {
        if let Some(dir) = std::env::var_os(root) {
            players.push(("VLC", PathBuf::from(dir).join(r"VideoLAN\VLC\vlc.exe")));
        }
    }
    #[cfg(target_os = "macos")]
    {
        players.push(("VLC", PathBuf::from("/Applications/VLC.app/Contents/MacOS/VLC")));
        players.push(("IINA", PathBuf::from("/Applications/IINA.app/Contents/MacOS/iina-cli")));
    }

    players.push(("VLC", PathBuf::from("vlc")));
    players.push(("mpv", PathBuf::from("mpv")));
    players
}

/// The page may only hand over web streams, never a file path or a player option.
fn is_stream_url(url: &str) -> bool {
    let lower = url.to_ascii_lowercase();
    lower.starts_with("http://") || lower.starts_with("https://")
}

/// Opens a stream in VLC, IINA or mpv and returns the player's name.
#[tauri::command]
fn open_external(url: String) -> Result<&'static str, String> {
    if !is_stream_url(&url) {
        return Err("Geçersiz yayın adresi.".into());
    }
    for (name, path) in external_players() {
        if path.is_absolute() && !path.exists() {
            continue;
        }
        let spawned = Command::new(&path)
            .arg(&url)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
        match spawned {
            Ok(_) => return Ok(name),
            Err(error) if error.kind() == ErrorKind::NotFound => continue,
            Err(error) => return Err(format!("{name} açılamadı: {error}")),
        }
    }
    Err("VLC veya mpv bulunamadı.".into())
}

/// Desktop shell around the same Vite app the TVs run. The HTTP plugin gives
/// the page a fetch() that runs in Rust, so Xtream panels and CDNs without
/// CORS headers work; the frontend swaps window.fetch for it at startup.
#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        // Must stay first: a second launch only brings the open window forward.
        // Two copies would also use up two of the account's connections.
        .plugin(tauri_plugin_single_instance::init(|app, _args, _cwd| {
            if let Some(window) = app.get_webview_window("main") {
                let _ = window.unminimize();
                let _ = window.set_focus();
            }
        }))
        .plugin(
            // Not FULLSCREEN: starting up in full screen after a film is confusing.
            tauri_plugin_window_state::Builder::default()
                .with_state_flags(StateFlags::SIZE | StateFlags::POSITION | StateFlags::MAXIMIZED)
                .build(),
        )
        .plugin(tauri_plugin_http::init())
        .invoke_handler(tauri::generate_handler![open_external])
        .run(tauri::generate_context!())
        .expect("error while running AFU IPTV");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_web_streams_reach_an_external_player() {
        assert!(is_stream_url("http://panel.example:8080/movie/u/p/1.mkv"));
        assert!(is_stream_url("HTTPS://cdn.example/a.m3u8"));
        assert!(!is_stream_url("--extraintf=http"));
        assert!(!is_stream_url("file:///C:/Windows/win.ini"));
        assert!(!is_stream_url(r"C:\film.mkv"));
    }
}
