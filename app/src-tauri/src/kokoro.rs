//! Port of LearnLayer/Voice/KokoroSpeech.swift @ main 2026-11-26: the English voice, Kokoro "af_heart", run on this
//! computer by a small Python helper (`resources/kokoro_speak.py`) that stays loaded, so each sentence takes about a
//! second and a half (faster than it is said). Free; nothing is sent anywhere.
//!
//! It needs a Kokoro install: a folder with a Python virtual environment (kokoro_onnx, soundfile) and
//! `models/kokoro-v1.0.onnx`, `models/voices-v1.0.bin`, named by `LEARNLAYER_KOKORO_ROOT` (the environment or
//! `config.json`). The Swift app pointed at one fixed folder; here the folder is configuration, so no
//! path of one computer is in the code. Without an install, or if the helper fails or is slow, `kokoro_wav` gives
//! nothing and the system's English voice speaks.

use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::{self, Receiver};
use std::sync::Mutex;
use std::time::Duration;

use crate::config;

pub const ROOT_KEY: &str = "LEARNLAYER_KOKORO_ROOT";
/// Loading takes about two seconds the first time; a sentence about one and a half.
const TIMEOUT: Duration = Duration::from_secs(12);
const SCRIPT: &str = include_str!("../resources/kokoro_speak.py");

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Install {
    pub python: PathBuf,
    pub model: PathBuf,
    pub voices: PathBuf,
}

/// The install under `root`, or None when a file is missing.
pub fn install(root: &Path) -> Option<Install> {
    let python = if cfg!(windows) {
        root.join(".venv").join("Scripts").join("python.exe")
    } else {
        root.join(".venv").join("bin").join("python")
    };
    let found = Install {
        python,
        model: root.join("models").join("kokoro-v1.0.onnx"),
        voices: root.join("models").join("voices-v1.0.bin"),
    };
    [&found.python, &found.model, &found.voices]
        .iter()
        .all(|path| path.is_file())
        .then_some(found)
}

fn configured_install() -> Option<Install> {
    let Some(root) = config::current_environment()
        .get(ROOT_KEY)
        .map(|root| root.trim().to_string())
    else {
        note("not configured");
        return None;
    };
    if root.is_empty() {
        note("not configured");
        return None;
    }
    let found = install(Path::new(&root));
    if found.is_none() {
        note(&format!("no install at {root}"));
    }
    found
}

/// Why the English voice fell back to the system's, in `kokoro-log.txt` (never the sentences: only what happened).
fn note(event: &str) {
    use std::io::Write as _;
    let path = config::data_dir().join("kokoro-log.txt");
    if std::fs::metadata(&path)
        .map(|meta| meta.len() > 64_000)
        .unwrap_or(false)
    {
        let _ = std::fs::remove_file(&path);
    }
    if let Ok(mut file) = std::fs::OpenOptions::new().create(true).append(true).open(path) {
        let seconds = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|elapsed| elapsed.as_secs())
            .unwrap_or(0);
        let _ = writeln!(file, "{seconds} {event}");
    }
}

struct Helper {
    child: Child,
    input: ChildStdin,
    lines: Receiver<String>,
}

impl Helper {
    fn start(install: &Install) -> Option<Helper> {
        let script = std::env::temp_dir().join("learnlayer-kokoro-speak.py");
        std::fs::write(&script, SCRIPT).ok()?;
        let mut child = Command::new(&install.python)
            .arg(&script)
            .arg(&install.model)
            .arg(&install.voices)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()
            .map_err(|error| note(&format!("did not start: {error}")))
            .ok()?;
        let input = child.stdin.take()?;
        let stdout = child.stdout.take()?;
        // A read in flight ends only when the helper does: lines come through a channel, so a timeout can stop it.
        let (sender, lines) = mpsc::channel();
        std::thread::spawn(move || {
            for line in BufReader::new(stdout).lines() {
                let Ok(line) = line else { break };
                if sender.send(line).is_err() {
                    break;
                }
            }
        });
        let mut helper = Helper { child, input, lines };
        let first = helper.next_line();
        if first.as_deref() == Some("ready") {
            note("ready");
            Some(helper)
        } else {
            note(&format!(
                "not ready: {}",
                first.unwrap_or_else(|| "no answer in time".into())
            ));
            helper.stop();
            None
        }
    }

    fn next_line(&mut self) -> Option<String> {
        self.lines.recv_timeout(TIMEOUT).ok()
    }

    fn stop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

struct State {
    helper: Option<Helper>,
    /// The helper failed to start once: the system voice speaks from then on, as on the Mac.
    broken: bool,
}

static STATE: Mutex<State> = Mutex::new(State {
    helper: None,
    broken: false,
});
static NEXT_FILE: AtomicU64 = AtomicU64::new(0);

/// `text` said by Kokoro Heart as WAV data, or None (no install, an error, or too slow). One sentence at a time, in the
/// order asked: the lock keeps the helper's answers in step with its requests.
pub fn wav(text: &str) -> Option<Vec<u8>> {
    let mut state = STATE.lock().ok()?;
    if state.helper.is_none() {
        if state.broken {
            return None;
        }
        let install = configured_install()?;
        match Helper::start(&install) {
            Some(helper) => state.helper = Some(helper),
            None => {
                state.broken = true;
                return None;
            }
        }
    }
    let text = text.trim();
    if text.is_empty() {
        return None;
    }
    let out = std::env::temp_dir().join(format!(
        "learnlayer-kokoro-{}-{}.wav",
        std::process::id(),
        NEXT_FILE.fetch_add(1, Ordering::Relaxed)
    ));
    let request = serde_json::json!({ "text": text, "out": out.to_string_lossy() }).to_string() + "\n";
    let helper = state.helper.as_mut()?;
    let reply = if helper
        .input
        .write_all(request.as_bytes())
        .and_then(|_| helper.input.flush())
        .is_ok()
    {
        helper.next_line()
    } else {
        None
    };
    let Some(reply) = reply else {
        // Timed out or closed: stopped, and started again for the next sentence.
        note("timed out or closed");
        if let Some(mut helper) = state.helper.take() {
            helper.stop();
        }
        let _ = std::fs::remove_file(&out);
        return None;
    };
    if reply != "ok" {
        note(&reply);
    }
    let audio = (reply == "ok").then(|| std::fs::read(&out).ok()).flatten();
    let _ = std::fs::remove_file(&out);
    audio
}

/// Whether an install is configured (the helper itself starts on the first sentence).
#[tauri::command]
pub fn kokoro_available() -> bool {
    configured_install().is_some() && !STATE.lock().map(|state| state.broken).unwrap_or(true)
}

/// One sentence in Kokoro's voice, as WAV bytes; an empty answer when it can't be said here.
#[tauri::command]
pub async fn kokoro_wav(text: String) -> tauri::ipc::Response {
    let bytes = tauri::async_runtime::spawn_blocking(move || wav(&text))
        .await
        .ok()
        .flatten()
        .unwrap_or_default();
    tauri::ipc::Response::new(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_install_needs_python_and_both_model_files() {
        let root = std::env::temp_dir().join(format!("learnlayer-kokoro-test-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        let python = if cfg!(windows) {
            root.join(".venv/Scripts/python.exe")
        } else {
            root.join(".venv/bin/python")
        };
        std::fs::create_dir_all(python.parent().unwrap()).unwrap();
        std::fs::create_dir_all(root.join("models")).unwrap();
        std::fs::write(&python, "").unwrap();
        std::fs::write(root.join("models/kokoro-v1.0.onnx"), "").unwrap();
        assert_eq!(install(&root), None);
        std::fs::write(root.join("models/voices-v1.0.bin"), "").unwrap();
        let found = install(&root).expect("an install");
        assert_eq!(found.python, python);
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn the_helper_script_answers_ready_ok_and_err() {
        assert!(SCRIPT.contains("print(\"ready\", flush=True)"));
        assert!(SCRIPT.contains("voice=\"af_heart\""));
    }
}
