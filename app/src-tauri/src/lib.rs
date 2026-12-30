//! The native side of LearnLayer: small commands for the interface. Whatever depends on the operating
//! system is in platform/, behind the Platform trait.

mod api;
pub mod config;
pub mod data_files;
mod kokoro;
mod platform;
pub mod session;
mod tray;
mod updates;

use tauri::{AppHandle, Emitter, Manager, State, WindowEvent};
use tauri_plugin_dialog::DialogExt;

use config::AppConfig;
use session::{AuthTokens, Handoff, ProfileFile, SecretStore, Session, SessionStatus};

pub(crate) const MAIN: &str = "main";
/// What Windows passes when it starts LearnLayer at sign-in: then only the pill and the tray icon appear.
const AUTOSTART_FLAG: &str = "--autostart";

struct AppState {
    config: AppConfig,
    http: reqwest::Client,
    session: Session<Box<dyn SecretStore>, ProfileFile>,
}

impl AppState {
    fn new() -> Self {
        AppState {
            config: AppConfig::current(),
            http: api::client(),
            session: Session::new(
                platform::current().secret_store(),
                ProfileFile(config::data_dir().join("account.json")),
            ),
        }
    }
}

/// Shows the LearnLayer window and, when a section is named, tells the interface to open it.
pub(crate) fn show_main_window(app: &AppHandle, route: Option<&str>) {
    let Some(window) = app.get_webview_window(MAIN) else {
        return;
    };
    let _ = window.show();
    let _ = window.unminimize();
    let _ = window.set_focus();
    if let Some(route) = route {
        let _ = app.emit_to(MAIN, "navigate", route);
    }
}

// MARK: Commands

/// Where the API and the site are, and whether this is a debug build. The interface asks once at start.
#[tauri::command]
fn app_config(state: State<'_, AppState>) -> AppConfig {
    state.config.clone()
}

#[tauri::command]
fn show_main(app: AppHandle, route: Option<String>) {
    show_main_window(&app, route.as_deref());
}

/// The frameless onboarding card uses the desktop behind the webview as its glass backdrop.
#[tauri::command]
fn main_window_shape(app: AppHandle, shape: String) {
    use tauri::{LogicalSize, Size};
    let Some(window) = app.get_webview_window(MAIN) else {
        return;
    };
    let bare = shape == "card";
    #[cfg(target_os = "macos")]
    {
        use window_vibrancy::{apply_vibrancy, clear_vibrancy, NSVisualEffectMaterial, NSVisualEffectState};
        // AppKit composites the desktop behind the window. Keep this on its UI thread.
        let card = window.clone();
        let _ = window.run_on_main_thread(move || {
            let _ = clear_vibrancy(&card);
            if bare {
                if let Err(error) = apply_vibrancy(
                    &card,
                    NSVisualEffectMaterial::Sidebar,
                    Some(NSVisualEffectState::Active),
                    Some(30.0),
                ) {
                    eprintln!("Could not apply the introduction backdrop: {error:?}");
                }
            }
        });
    }
    #[cfg(target_os = "windows")]
    if bare {
        let _ = window_vibrancy::apply_acrylic(&window, Some((110, 115, 125, 24)));
    } else {
        let _ = window_vibrancy::clear_acrylic(&window);
    }
    if shape == "depart" {
        return;
    }
    let (width, height) = match shape.as_str() {
        "card" => (520.0, 620.0),
        _ => (1100.0, 720.0),
    };
    let _ = window.set_decorations(!bare);
    let _ = window.set_shadow(!bare);
    let _ = window.set_resizable(!bare);
    let _ = window.set_min_size(if bare {
        None
    } else {
        Some(Size::Logical(LogicalSize::new(860.0, 560.0)))
    });
    let _ = window.set_size(Size::Logical(LogicalSize::new(width, height)));
    // Centred from the new size: `center()` reads the window's size, which on a Mac is still the old one here.
    match window.current_monitor() {
        Ok(Some(monitor)) => {
            use tauri::{PhysicalPosition, Position};
            let scale = monitor.scale_factor();
            let area = monitor.work_area();
            let x = f64::from(area.position.x) + (f64::from(area.size.width) - width * scale) / 2.0;
            let y = f64::from(area.position.y) + (f64::from(area.size.height) - height * scale) / 2.0;
            let _ = window.set_position(Position::Physical(PhysicalPosition::new(
                x.max(f64::from(area.position.x)).round() as i32,
                y.max(f64::from(area.position.y)).round() as i32,
            )));
        }
        _ => {
            let _ = window.center();
        }
    }
    #[cfg(target_os = "macos")]
    if bare {
        // After AppKit has applied the new style and size, which drop the web view's focus.
        std::thread::spawn(move || {
            std::thread::sleep(std::time::Duration::from_millis(150));
            platform::macos::take_keyboard(&window);
        });
    }
}

/// Carry the shrinking card to the pill, without changing its webview's layout during the animation.
/// The caller restores the normal window only after the last move.
#[tauri::command]
async fn onboarding_depart(app: AppHandle, bottom: bool) -> Option<()> {
    use tauri::PhysicalPosition;
    let card = app.get_webview_window(MAIN)?;
    let pill = app.get_webview_window("pill")?;
    if !pill.is_visible().ok()? {
        return None;
    }
    let from = card.outer_position().ok()?;
    let size = card.outer_size().ok()?;
    let target = pill.outer_position().ok()?;
    let pill_size = pill.outer_size().ok()?;
    let x = target.x + (pill_size.width as i32 - size.width as i32) / 2;
    let y = if bottom {
        target.y + pill_size.height as i32 - size.height as i32
    } else {
        target.y
    };
    let start = std::time::Instant::now();
    loop {
        let t = (start.elapsed().as_secs_f64() / 0.62).min(1.0);
        let ease = t * t * (3.0 - 2.0 * t);
        let lerp = |a: i32, b: i32| a + (f64::from(b - a) * ease).round() as i32;
        card.set_position(PhysicalPosition::new(lerp(from.x, x), lerp(from.y, y)))
            .ok()?;
        if t >= 1.0 {
            return Some(());
        }
        tokio::time::sleep(std::time::Duration::from_millis(16)).await;
    }
}

#[tauri::command]
fn session_status(state: State<'_, AppState>) -> SessionStatus {
    state.session.status()
}

/// The access token, or null when signed out. Fails with «unavailable» (ui/native.ts) when there is a session and the
/// server can't be reached to renew it.
#[tauri::command]
async fn session_access_token(state: State<'_, AppState>, force: bool) -> Result<Option<String>, &'static str> {
    state
        .session
        .access_token(force, |refresh_token| {
            api::refresh(&state.http, &state.config.api_base, refresh_token)
        })
        .await
        .map_err(|_| "unavailable")
}

#[tauri::command]
fn session_save(state: State<'_, AppState>, tokens: AuthTokens) -> bool {
    state.session.save(&tokens)
}

#[tauri::command]
async fn session_sign_out(state: State<'_, AppState>) -> Result<(), ()> {
    if let Some(tokens) = state.session.load() {
        api::logout(
            &state.http,
            &state.config.api_base,
            &tokens.access_token,
            &tokens.refresh_token,
        )
        .await;
    }
    state.session.clear();
    Ok(())
}

#[tauri::command]
fn session_clear(state: State<'_, AppState>) {
    state.session.clear();
}

#[tauri::command]
fn session_remember_user_id(state: State<'_, AppState>, id: String) {
    state.session.remember_user_id(&id);
}

#[tauri::command]
fn session_save_handoff(app_state: State<'_, AppState>, verifier: String, state: String) -> bool {
    app_state.session.save_handoff(&verifier, &state)
}

#[tauri::command]
fn session_load_handoff(state: State<'_, AppState>) -> Option<Handoff> {
    state.session.load_handoff()
}

#[tauri::command]
fn session_clear_handoff(state: State<'_, AppState>) {
    state.session.clear_handoff();
}

/// The memory-sync keys of one account (`device.<user>`, `memory.<user>`), base64, in the system's secret store
/// under `memory-sync.<name>` (the Mac keeps them in the Keychain). Only these names: the page can never reach the
/// session tokens through here.
fn memory_secret_account(name: &str) -> Option<String> {
    let allowed = (name.starts_with("device.") || name.starts_with("memory."))
        && name.len() <= 120
        && name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'));
    allowed.then(|| format!("memory-sync.{name}"))
}

#[tauri::command]
fn memory_secret_read(name: String) -> Option<String> {
    let account = memory_secret_account(&name)?;
    platform::current().secret_store().read(&account)
}

#[tauri::command]
fn memory_secret_write(name: String, value: Option<String>) -> bool {
    let Some(account) = memory_secret_account(&name) else {
        return false;
    };
    let store = platform::current().secret_store();
    match value {
        Some(value) => store.write(&account, &value),
        None => {
            store.delete(&account);
            true
        }
    }
}

/// Asks where to save, then writes the text there. `false` when the student cancelled.
#[tauri::command]
async fn save_text_file(app: AppHandle, default_name: String, contents: String) -> Result<bool, String> {
    let Some(path) = app.dialog().file().set_file_name(default_name).blocking_save_file() else {
        return Ok(false);
    };
    let path = path.into_path().map_err(|error| error.to_string())?;
    std::fs::write(path, contents).map_err(|error| error.to_string())?;
    Ok(true)
}

pub fn run() {
    let context = tauri::generate_context!();
    let updates_on = updates::configured(&context);
    let builder = tauri::Builder::default()
        // No raw input: tao registers this process for raw keyboard and mouse input, which nothing here reads, and
        // Windows stops calling a process's own low-level keyboard hook while one of its windows is in front. The
        // talk key was then never seen with the stage open (platform/windows/anywhere/hook.rs).
        .device_event_filter(tauri::DeviceEventFilter::Always)
        // First, so a second launch (a click on a `learnlayer://` link) hands its link to this one and exits.
        .plugin(tauri_plugin_single_instance::init(|app, _arguments, _directory| {
            show_main_window(app, None);
        }))
        .plugin(tauri_plugin_deep_link::init())
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_http::init())
        .plugin(tauri_plugin_dialog::init())
        // "Start with Windows" (Settings › General), off until the student turns it on.
        .plugin(tauri_plugin_autostart::init(
            tauri_plugin_autostart::MacosLauncher::LaunchAgent,
            Some(vec![AUTOSTART_FLAG]),
        ));
    let builder = if updates_on {
        builder.plugin(tauri_plugin_updater::Builder::new().build())
    } else {
        builder
    };
    builder
        // The microphone is the app's own (the talk key, the introduction's level bars), and only the app's own pages
        // load here: no browser prompt naming "localhost". Windows' own microphone privacy setting still decides.
        .on_permission_request(|_, kind| match kind {
            tauri::webview::PermissionKind::Microphone => tauri::webview::PermissionResponse::Allow,
            _ => tauri::webview::PermissionResponse::Default,
        })
        .manage(AppState::new())
        .manage(updates::PendingUpdate::default())
        .invoke_handler(tauri::generate_handler![
            app_config,
            show_main,
            main_window_shape,
            onboarding_depart,
            session_status,
            session_access_token,
            session_save,
            session_sign_out,
            session_clear,
            session_remember_user_id,
            session_save_handoff,
            session_load_handoff,
            session_clear_handoff,
            save_text_file,
            memory_secret_read,
            memory_secret_write,
            platform::pill_resize,
            platform::pill_notch,
            platform::pill_placement,
            platform::pill_drag,
            platform::pill_hide_for,
            platform::pill_show,
            platform::package_startup,
            platform::package_startup_set,
            platform::anywhere_set_enabled,
            platform::anywhere_picture,
            platform::anywhere_pdf,
            platform::anywhere_close,
            platform::anywhere_interactive,
            platform::anywhere_explain_selection,
            platform::anywhere_capture_area,
            platform::anywhere_capture_text,
            platform::local_openrouter_key,
            platform::talk_key_set,
            platform::permissions_state,
            platform::stage_safe_insets,
            platform::permission_request,
            tray::set_tray_labels,
            kokoro::kokoro_available,
            kokoro::kokoro_wav,
            data_files::analogy_debug_enabled,
            data_files::analogy_debug,
            data_files::data_file_read,
            data_files::data_file_write,
            updates::update_install,
            updates::update_ready,
        ])
        .setup(move |app| {
            // The installer registers `learnlayer://`; a debug build registers it for this user itself.
            #[cfg(debug_assertions)]
            {
                use tauri_plugin_deep_link::DeepLinkExt;
                let _ = app.deep_link().register_all();
            }
            tray::create(app.handle())?;
            platform::current().create_pill(app.handle())?;
            // Alt-click is on until Settings turns it off; if the hooks can't start, the app still runs.
            if let Err(error) = platform::current().start_anywhere(app.handle(), true) {
                eprintln!("Alt-click is unavailable: {error}");
            }
            // The window starts hidden (tauri.conf.json): it shows unless Windows started the app at sign-in.
            if !std::env::args().any(|argument| argument == AUTOSTART_FLAG) {
                show_main_window(app.handle(), None);
            }
            if updates_on {
                updates::start(app.handle());
            }
            Ok(())
        })
        .on_window_event(|window, event| {
            // Closing the LearnLayer window hides it: the pill and the tray icon keep the app alive.
            if window.label() == MAIN {
                if let WindowEvent::CloseRequested { api, .. } = event {
                    api.prevent_close();
                    let _ = window.hide();
                }
            }
        })
        .build(context)
        .expect("error while building LearnLayer")
        .run(|_app, _event| {
            // The Dock icon (or opening the app) while it runs: the window comes back, as in the Swift app.
            #[cfg(target_os = "macos")]
            if let tauri::RunEvent::Reopen { .. } = _event {
                show_main_window(_app, None);
            }
        });
}
