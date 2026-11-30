//! The black pill (the Mac's notch): always on top, never takes the focus, not in Alt-Tab or the taskbar. Port of
//! the window half of LearnLayer/Notch/NotchPillController.swift @ ref 2026-11-04; the drawing is `ui/windows/pill/`.
//!
//! On Windows it rests against an edge of the work area (bottom right, above the taskbar, by default), the student
//! can drag it along the top or the bottom edge of any monitor, and the place is kept in `pill.json`. A monitor that
//! is gone sends it back to the default place. «Hide for 1 hour» hides it until that time, across a restart.

use std::ffi::c_void;
use std::path::PathBuf;
use std::sync::{Mutex, MutexGuard, OnceLock};
use std::time::Duration;

use serde::{Deserialize, Serialize};
use tauri::{AppHandle, Emitter, Manager, Monitor, WebviewUrl, WebviewWindow, WebviewWindowBuilder};

use super::pill_geometry::{contains, follow, frame, saved_monitor, Edge, Rect, Spot, DEFAULT_SPOT};

pub const LABEL: &str = "pill";
/// At rest (CLAUDE.md §7: about 180×32).
pub const IDLE_WIDTH: f64 = 180.0;
pub const IDLE_HEIGHT: f64 = 32.0;
/// How often a change of monitors or of the taskbar is looked for.
const WATCH_EVERY: Duration = Duration::from_secs(3);

const GWL_EXSTYLE: i32 = -20;
const WS_EX_TOOLWINDOW: isize = 0x0000_0080;
const WS_EX_NOACTIVATE: isize = 0x0800_0000;
const SWP_NOZORDER: u32 = 0x0004;
const SWP_NOACTIVATE: u32 = 0x0010;

#[link(name = "user32")]
extern "system" {
    fn GetWindowLongPtrW(hwnd: *mut c_void, index: i32) -> isize;
    fn SetWindowLongPtrW(hwnd: *mut c_void, index: i32, value: isize) -> isize;
    fn SetWindowPos(hwnd: *mut c_void, after: *mut c_void, x: i32, y: i32, cx: i32, cy: i32, flags: u32) -> i32;
}

/// What `pill.json` keeps: the monitor and the spot the student dragged the pill to, and when «Hide for 1 hour» ends.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Saved {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    monitor: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    edge: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    along: Option<f64>,
    /// Seconds since 1970 (UTC).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    hidden_until: Option<i64>,
}

impl Saved {
    fn spot(&self) -> Option<Spot> {
        Some(Spot {
            edge: Edge::named(self.edge.as_deref()?),
            along: self.along?,
        })
    }
}

#[derive(Default)]
struct State {
    saved: Saved,
    /// The size the interface asked for, in logical pixels.
    size: Option<(f64, f64)>,
    /// While dragging: how far right of the pill's centre the pointer holds it, and where it is now.
    grab: Option<i32>,
    dragged: Option<(Option<String>, Spot)>,
    /// What was last applied, so the watch only moves the window when something changed.
    frame: Option<Rect>,
    edge: Option<Edge>,
}

fn state() -> MutexGuard<'static, State> {
    static STATE: OnceLock<Mutex<State>> = OnceLock::new();
    STATE
        .get_or_init(|| Mutex::new(State::default()))
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

fn file() -> PathBuf {
    crate::config::data_dir().join("pill.json")
}

fn load() -> Saved {
    std::fs::read(file())
        .ok()
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

fn store(saved: &Saved) {
    let path = file();
    if let Some(folder) = path.parent() {
        let _ = std::fs::create_dir_all(folder);
    }
    if let Ok(bytes) = serde_json::to_vec_pretty(saved) {
        let _ = std::fs::write(path, bytes);
    }
}

fn now() -> i64 {
    chrono::Utc::now().timestamp()
}

pub fn create(app: &AppHandle) -> tauri::Result<WebviewWindow> {
    let window = WebviewWindowBuilder::new(app, LABEL, WebviewUrl::App("pill.html".into()))
        .title("LearnLayer")
        .inner_size(IDLE_WIDTH, IDLE_HEIGHT)
        .decorations(false)
        .transparent(true)
        .shadow(false)
        .always_on_top(true)
        .skip_taskbar(true)
        .resizable(false)
        .maximizable(false)
        .minimizable(false)
        .focused(false)
        .visible(false)
        .build()?;
    keep_out_of_alt_tab(&window);
    let saved = load();
    let hidden_until = saved.hidden_until.filter(|until| *until > now());
    state().saved = Saved { hidden_until, ..saved };
    place(&window, IDLE_WIDTH, IDLE_HEIGHT)?;
    match hidden_until {
        Some(until) => show_at(app, until),
        None => window.show()?,
    }
    watch(app);
    Ok(window)
}

/// A tool window is not listed in Alt-Tab; no-activate keeps the app underneath in front when
/// the pointer only passes over the pill.
fn keep_out_of_alt_tab(window: &WebviewWindow) {
    let Ok(hwnd) = window.hwnd() else { return };
    let handle = hwnd.0;
    // SAFETY: `handle` is the live top-level window Tauri just created, on the thread that owns it.
    unsafe {
        let style = GetWindowLongPtrW(handle, GWL_EXSTYLE);
        SetWindowLongPtrW(handle, GWL_EXSTYLE, style | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
    }
}

fn work_area(monitor: &Monitor) -> Rect {
    let area = monitor.work_area();
    Rect {
        x: area.position.x,
        y: area.position.y,
        width: area.size.width as i32,
        height: area.size.height as i32,
    }
}

fn whole(monitor: &Monitor) -> Rect {
    Rect {
        x: monitor.position().x,
        y: monitor.position().y,
        width: monitor.size().width as i32,
        height: monitor.size().height as i32,
    }
}

/// The monitor and the spot the pill belongs on now: the dragged one while dragging, else the saved one, else the
/// default (bottom right of the primary monitor). Never called with the state locked: asking for monitors waits on
/// the main thread.
fn target(window: &WebviewWindow, saved: &Saved, dragged: Option<(Option<String>, Spot)>) -> Option<(Monitor, Spot)> {
    let monitors = window.available_monitors().ok()?;
    let names: Vec<Option<String>> = monitors.iter().map(|monitor| monitor.name().cloned()).collect();
    let primary = || {
        window
            .primary_monitor()
            .ok()
            .flatten()
            .or_else(|| monitors.first().cloned())
    };
    if let Some((name, spot)) = dragged {
        let index = saved_monitor(name.as_deref(), &names);
        return index
            .map(|index| monitors[index].clone())
            .or_else(primary)
            .map(|monitor| (monitor, spot));
    }
    match (saved.monitor.as_deref(), saved.spot()) {
        (Some(name), Some(spot)) => match saved_monitor(Some(name), &names) {
            Some(index) => Some((monitors[index].clone(), spot)),
            None => primary().map(|monitor| (monitor, DEFAULT_SPOT)),
        },
        // A monitor Windows gave no name: the spot is kept on the primary one.
        (None, Some(spot)) => primary().map(|monitor| (monitor, spot)),
        _ => primary().map(|monitor| (monitor, DEFAULT_SPOT)),
    }
}

fn apply(window: &WebviewWindow, at: Rect) {
    let Ok(hwnd) = window.hwnd() else { return };
    // SAFETY: the pill's own live window. One call moves and sizes it together, so growing upward never shows a frame
    // that hangs below the taskbar.
    unsafe {
        SetWindowPos(
            hwnd.0,
            std::ptr::null_mut(),
            at.x,
            at.y,
            at.width,
            at.height,
            SWP_NOZORDER | SWP_NOACTIVATE,
        );
    }
}

/// Puts the pill where it belongs at `width`×`height` logical pixels, and tells the interface which edge it rests
/// against when that changed (it opens away from the edge).
pub fn place(window: &WebviewWindow, width: f64, height: f64) -> tauri::Result<()> {
    let (saved, dragged) = {
        let mut state = state();
        state.size = Some((width, height));
        (state.saved.clone(), state.dragged.clone())
    };
    let Some((monitor, spot)) = target(window, &saved, dragged) else {
        return Ok(());
    };
    let at = frame(work_area(&monitor), monitor.scale_factor(), spot, width, height);
    let edge_changed = {
        let mut state = state();
        let changed_frame = state.frame != Some(at);
        let edge_changed = state.edge != Some(spot.edge);
        state.frame = Some(at);
        state.edge = Some(spot.edge);
        if !changed_frame && !edge_changed {
            return Ok(());
        }
        edge_changed
    };
    apply(window, at);
    if edge_changed {
        let _ = window.emit_to(LABEL, "pill-edge", spot.edge.name());
    }
    Ok(())
}

/// The interface asks for room when the pill opens, and gives it back when it closes.
pub fn resize(app: &AppHandle, width: f64, height: f64) -> Result<(), String> {
    let window = app.get_webview_window(LABEL).ok_or("no pill window")?;
    let width = width.clamp(IDLE_WIDTH, 720.0);
    let height = height.clamp(IDLE_HEIGHT, 480.0);
    place(&window, width, height).map_err(|error| error.to_string())
}

/// `{edge}`: which edge the pill rests against now, for the interface to open away from it.
pub fn placement() -> serde_json::Value {
    let edge = state().edge.unwrap_or(DEFAULT_SPOT.edge);
    serde_json::json!({ "edge": edge.name() })
}

/// The interface drags the pill: "start" when the pointer has moved far enough, "move" on each move, "end" when it
/// lets go (the place is saved then). The pointer is read here, in physical pixels, so mixed scales don't matter.
pub fn drag(app: &AppHandle, phase: &str) -> Result<serde_json::Value, String> {
    let window = app.get_webview_window(LABEL).ok_or("no pill window")?;
    let pointer = app.cursor_position().map_err(|error| error.to_string())?;
    let (pointer_x, pointer_y) = (pointer.x.round() as i32, pointer.y.round() as i32);
    match phase {
        "start" => {
            let position = window.outer_position().map_err(|error| error.to_string())?;
            let size = window.outer_size().map_err(|error| error.to_string())?;
            let centre = position.x + size.width as i32 / 2;
            state().grab = Some(pointer_x - centre);
        }
        "move" => {
            let Some(grab) = state().grab else {
                return Ok(placement());
            };
            let monitors = window.available_monitors().map_err(|error| error.to_string())?;
            let under = monitors
                .iter()
                .find(|monitor| contains(whole(monitor), pointer_x, pointer_y))
                .or_else(|| monitors.first());
            let Some(monitor) = under else {
                return Ok(placement());
            };
            let spot = follow(work_area(monitor), pointer_x, pointer_y, grab);
            let size = {
                let mut state = state();
                state.dragged = Some((monitor.name().cloned(), spot));
                state.size.unwrap_or((IDLE_WIDTH, IDLE_HEIGHT))
            };
            place(&window, size.0, size.1).map_err(|error| error.to_string())?;
        }
        _ => {
            let saved = {
                let mut state = state();
                state.grab = None;
                let Some((monitor, spot)) = state.dragged.take() else {
                    return Ok(placement());
                };
                state.saved.monitor = monitor;
                state.saved.edge = Some(spot.edge.name().to_string());
                state.saved.along = Some(spot.along);
                state.saved.clone()
            };
            store(&saved);
        }
    }
    Ok(placement())
}

/// Every few seconds: a monitor unplugged, the taskbar moved or the scale changed puts the pill back in its place.
fn watch(app: &AppHandle) {
    let app = app.clone();
    std::thread::spawn(move || loop {
        std::thread::sleep(WATCH_EVERY);
        let Some(window) = app.get_webview_window(LABEL) else {
            return;
        };
        let (dragging, size) = {
            let state = state();
            (state.grab.is_some(), state.size)
        };
        if dragging {
            continue;
        }
        let (width, height) = size.unwrap_or((IDLE_WIDTH, IDLE_HEIGHT));
        let _ = place(&window, width, height);
    });
}

/// Whether «Hide for 1 hour» is on now.
pub fn hidden() -> bool {
    state().saved.hidden_until.is_some_and(|until| until > now())
}

/// «Hide for 1 hour» (from the pill or the tray menu): the pill goes away until then, even across a restart.
pub fn hide_for(app: &AppHandle, minutes: u64) {
    let until = now() + (minutes.clamp(1, 24 * 60) * 60) as i64;
    let saved = {
        let mut state = state();
        state.saved.hidden_until = Some(until);
        state.saved.clone()
    };
    store(&saved);
    if let Some(window) = app.get_webview_window(LABEL) {
        let _ = window.hide();
    }
    crate::tray::refresh(app);
    show_at(app, until);
}

/// «Show the pill» in the tray menu, or the hour is over.
pub fn show(app: &AppHandle) {
    let saved = {
        let mut state = state();
        state.saved.hidden_until = None;
        state.saved.clone()
    };
    store(&saved);
    if let Some(window) = app.get_webview_window(LABEL) {
        let _ = window.show();
    }
    crate::tray::refresh(app);
}

/// Shows the pill at `until`, unless it was shown, or hidden again for longer, in the meantime.
fn show_at(app: &AppHandle, until: i64) {
    let app = app.clone();
    std::thread::spawn(move || {
        let wait = (until - now()).max(0) as u64;
        std::thread::sleep(Duration::from_secs(wait));
        if state().saved.hidden_until == Some(until) {
            let handle = app.clone();
            let _ = app.run_on_main_thread(move || show(&handle));
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_saved_file_round_trips_and_reads_old_or_partial_files() {
        let saved = Saved {
            monitor: Some(r"\\.\DISPLAY2".into()),
            edge: Some("top".into()),
            along: Some(0.25),
            hidden_until: Some(1_800_000_000),
        };
        let text = serde_json::to_string(&saved).unwrap();
        assert!(text.contains("hiddenUntil"));
        assert_eq!(serde_json::from_str::<Saved>(&text).unwrap(), saved);
        assert_eq!(
            saved.spot(),
            Some(Spot {
                edge: Edge::Top,
                along: 0.25
            })
        );
        let empty: Saved = serde_json::from_str("{}").unwrap();
        assert_eq!(empty, Saved::default());
        assert_eq!(empty.spot(), None);
    }
}
