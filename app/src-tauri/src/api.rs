//! The two API calls the native side makes itself: refreshing the session and ending it.
//! Everything else goes through `core/ai/backendClient.ts`.

use std::time::Duration;

use serde_json::json;

use crate::config;
use crate::session::{AuthTokens, Refreshed};

pub fn client() -> reqwest::Client {
    reqwest::Client::builder()
        .timeout(Duration::from_secs(30))
        .build()
        .unwrap_or_else(|_| reqwest::Client::new())
}

/// `POST /v1/auth/refresh`. Only the server's own refusal ends the session. No answer, a server that is down or an
/// answer that can't be read says nothing about it, so the tokens stay for the next try (2026-12-24: the test server
/// failed for some minutes and signed the student out; the Mac did the same).
pub async fn refresh(http: &reqwest::Client, api_base: &str, refresh_token: String) -> Refreshed {
    let answer = http
        .post(config::endpoint("/v1/auth/refresh", api_base))
        .header("Accept", "application/json")
        .json(&json!({ "refreshToken": refresh_token }))
        .send()
        .await;
    let Ok(response) = answer else {
        return Refreshed::Unavailable;
    };
    if is_refusal(response.status()) {
        return Refreshed::Refused;
    }
    if !response.status().is_success() {
        return Refreshed::Unavailable;
    }
    match response.json::<AuthTokens>().await {
        Ok(tokens) => Refreshed::Renewed(tokens),
        Err(_) => Refreshed::Unavailable,
    }
}

/// The server answers 401 for every refresh token it no longer takes (expired, revoked, already used, no account).
fn is_refusal(status: reqwest::StatusCode) -> bool {
    status == reqwest::StatusCode::UNAUTHORIZED
}

/// `POST /v1/auth/logout`. The session is forgotten here whether or not the server answers.
pub async fn logout(http: &reqwest::Client, api_base: &str, access_token: &str, refresh_token: &str) {
    let _ = http
        .post(config::endpoint("/v1/auth/logout", api_base))
        .header("Accept", "application/json")
        .bearer_auth(access_token)
        .json(&json!({ "refreshToken": refresh_token }))
        .send()
        .await;
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Read, Write};
    use std::net::TcpListener;

    /// Answers one request with `status` and `body`, on this computer.
    fn server(status: &'static str, body: &'static str) -> String {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let base = format!("http://{}", listener.local_addr().unwrap());
        std::thread::spawn(move || {
            let (mut stream, _) = listener.accept().unwrap();
            let mut request = Vec::new();
            let mut chunk = [0u8; 1024];
            // The whole request is read before the answer, or closing the socket could reset it.
            while !String::from_utf8_lossy(&request).contains("refreshToken") {
                let read = stream.read(&mut chunk).unwrap();
                if read == 0 {
                    break;
                }
                request.extend_from_slice(&chunk[..read]);
            }
            let length = body.len();
            write!(
                stream,
                "HTTP/1.1 {status}\r\nContent-Type: application/json\r\nContent-Length: {length}\r\nConnection: close\r\n\r\n{body}"
            )
            .unwrap();
        });
        base
    }

    async fn refreshed(base: &str) -> Refreshed {
        let http = reqwest::Client::builder().no_proxy().build().unwrap();
        refresh(&http, base, "r1".into()).await
    }

    #[tokio::test]
    async fn only_a_401_ends_the_session() {
        let refused = server(
            "401 Unauthorized",
            r#"{"error":{"code":"unauthorized","message":"Sign in again."}}"#,
        );
        assert_eq!(refreshed(&refused).await, Refreshed::Refused);
        for status in [
            "403 Forbidden",
            "429 Too Many Requests",
            "500 Internal Server Error",
            "503 Service Unavailable",
        ] {
            let down = server(status, "error code: 1102");
            assert_eq!(refreshed(&down).await, Refreshed::Unavailable, "{status}");
        }
    }

    #[tokio::test]
    async fn no_answer_or_an_unreadable_one_is_not_a_refusal() {
        let closed = {
            let listener = TcpListener::bind("127.0.0.1:0").unwrap();
            format!("http://{}", listener.local_addr().unwrap())
        };
        assert_eq!(refreshed(&closed).await, Refreshed::Unavailable);
        let page = server("200 OK", "<html>Sign in to this Wi-Fi</html>");
        assert_eq!(refreshed(&page).await, Refreshed::Unavailable);
    }

    #[tokio::test]
    async fn the_new_pair_is_read() {
        let base = server(
            "200 OK",
            r#"{"accessToken":"a2","refreshToken":"r2","accessExpiresAt":"2026-10-26T12:00:00Z","user":{"id":"u1","email":"ana@escola.pt"}}"#,
        );
        let Refreshed::Renewed(tokens) = refreshed(&base).await else {
            panic!("not renewed");
        };
        assert_eq!(tokens.refresh_token, "r2");
    }
}
