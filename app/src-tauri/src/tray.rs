//! The notification-area icon: «Open window», «Settings», «Quit» (CLAUDE.md §3.5), and on Windows «Hide the pill
//! for 1 hour» / «Show the pill».

use std::sync::Mutex;

use tauri::menu::{Menu, MenuItem};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::AppHandle;

use crate::platform;
use crate::show_main_window;

const TRAY_ID: &str = "learnlayer";
/// How long «Hide the pill for 1 hour» hides it.
const PILL_HIDE_MINUTES: u64 = 60;

/// The labels the interface sent last, so the menu can be built again when the pill is hidden or shown.
static LABELS: Mutex<Option<TrayLabels>> = Mutex::new(None);

#[derive(Debug, Clone, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TrayLabels {
    pub open: String,
    pub settings: String,
    pub quit: String,
    #[serde(default = "default_hide_pill")]
    pub hide_pill: String,
    #[serde(default = "default_show_pill")]
    pub show_pill: String,
}

fn default_hide_pill() -> String {
    "Hide the pill for 1 hour".into()
}

fn default_show_pill() -> String {
    "Show the pill".into()
}

impl Default for TrayLabels {
    fn default() -> Self {
        TrayLabels {
            open: "Open window".into(),
            settings: "Settings".into(),
            quit: "Quit LearnLayer".into(),
            hide_pill: default_hide_pill(),
            show_pill: default_show_pill(),
        }
    }
}

fn menu(app: &AppHandle, labels: &TrayLabels) -> tauri::Result<Menu<tauri::Wry>> {
    let open = MenuItem::with_id(app, "open", &labels.open, true, None::<&str>)?;
    let settings = MenuItem::with_id(app, "settings", &labels.settings, true, None::<&str>)?;
    let quit = MenuItem::with_id(app, "quit", &labels.quit, true, None::<&str>)?;
    // Only where the pill can be hidden (Windows): a Mac's menu stays as it was.
    match platform::current().pill_hidden() {
        Some(hidden) => {
            let label = if hidden { &labels.show_pill } else { &labels.hide_pill };
            let pill = MenuItem::with_id(app, "pill", label, true, None::<&str>)?;
            Menu::with_items(app, &[&open, &settings, &pill, &quit])
        }
        None => Menu::with_items(app, &[&open, &settings, &quit]),
    }
}

fn current_labels() -> TrayLabels {
    LABELS
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
        .clone()
        .unwrap_or_default()
}

/// Builds the menu again (the pill was hidden or came back), with the labels the interface sent.
pub fn refresh(app: &AppHandle) {
    let Some(tray) = app.tray_by_id(TRAY_ID) else { return };
    if let Ok(menu) = menu(app, &current_labels()) {
        let _ = tray.set_menu(Some(menu));
    }
}

pub fn create(app: &AppHandle) -> tauri::Result<()> {
    let mut builder = TrayIconBuilder::with_id(TRAY_ID)
        .tooltip("LearnLayer")
        .menu(&menu(app, &TrayLabels::default())?)
        .show_menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id().as_ref() {
            "open" => show_main_window(app, None),
            "settings" => show_main_window(app, Some("general")),
            "pill" => {
                match platform::current().pill_hidden() {
                    Some(true) => platform::current().show_pill(app),
                    Some(false) => platform::current().hide_pill_for(app, PILL_HIDE_MINUTES),
                    None => {}
                }
                refresh(app);
            }
            "quit" => app.exit(0),
            _ => {}
        })
        .on_tray_icon_event(|tray, event| {
            if let TrayIconEvent::Click {
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                ..
            } = event
            {
                show_main_window(tray.app_handle(), None);
            }
        });
    // macOS: the one-colour symbol as a template image, so the menu bar tints it for light and dark bars.
    // Windows: the colour app icon, as the other notification-area icons are.
    #[cfg(target_os = "macos")]
    {
        builder = builder
            .icon(tauri::include_image!("icons/tray-template.png"))
            .icon_as_template(true);
    }
    #[cfg(not(target_os = "macos"))]
    {
        if let Some(icon) = app.default_window_icon() {
            builder = builder.icon(icon.clone());
        }
    }
    builder.build(app)?;
    Ok(())
}

/// The interface knows the language, so it sends the labels once it has loaded.
#[tauri::command]
pub fn set_tray_labels(app: AppHandle, labels: TrayLabels) -> Result<(), String> {
    let tray = app.tray_by_id(TRAY_ID).ok_or("no tray icon")?;
    let menu = menu(&app, &labels).map_err(|error| error.to_string())?;
    *LABELS.lock().unwrap_or_else(|poisoned| poisoned.into_inner()) = Some(labels);
    tray.set_menu(Some(menu)).map_err(|error| error.to_string())
}
