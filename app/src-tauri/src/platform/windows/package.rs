//! The app installed as a package (MSIX, from the Microsoft Store). Windows keeps what a package writes to the registry
//! to itself, so the Run key of the autostart plugin does nothing there: "Start with Windows" is the startup task that
//! `packaging/msix/AppxManifest.xml` declares.

use windows::core::HSTRING;
use windows::ApplicationModel::{Package, StartupTask, StartupTaskState};

/// `TaskId` in the package's manifest.
const STARTUP_TASK: &str = "LearnLayerStartup";

/// True when this process has a package identity; the installer from the site has none.
fn packaged() -> bool {
    Package::Current().is_ok()
}

fn is_on(state: StartupTaskState) -> bool {
    state == StartupTaskState::Enabled || state == StartupTaskState::EnabledByPolicy
}

fn task() -> windows::core::Result<StartupTask> {
    StartupTask::GetAsync(&HSTRING::from(STARTUP_TASK))?.join()
}

/// None outside a package.
pub fn startup() -> Option<bool> {
    packaged().then(|| task().and_then(|task| task.State()).is_ok_and(is_on))
}

/// None outside a package; otherwise the state Windows left the task in. A student who turned it off in Task Manager
/// can only turn it on again there.
pub fn set_startup(on: bool) -> Option<Result<bool, String>> {
    packaged().then(|| change(on).map_err(|error| error.to_string()))
}

fn change(on: bool) -> windows::core::Result<bool> {
    let task = task()?;
    if on {
        return task.RequestEnableAsync()?.join().map(is_on);
    }
    task.Disable()?;
    task.State().map(is_on)
}
