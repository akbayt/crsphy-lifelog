//! Google sign-in with the browser and a loopback redirect (OAuth 2.0 with
//! PKCE), and access tokens that refresh themselves. The same flow works on
//! Android and macOS.

use std::io::{BufRead, BufReader, Write};
use std::net::TcpListener;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use anyhow::{anyhow, bail, Result};
use base64::Engine;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

const AUTH_URL: &str = "https://accounts.google.com/o/oauth2/v2/auth";
const TOKEN_URL: &str = "https://oauth2.googleapis.com/token";
const SCOPE: &str = "https://www.googleapis.com/auth/drive";

#[derive(Clone, Serialize, Deserialize)]
struct Credentials {
    access_token: String,
    refresh_token: String,
    /// Epoch seconds.
    expires_at: i64,
}

#[derive(Deserialize)]
struct TokenResponse {
    access_token: String,
    expires_in: i64,
    refresh_token: Option<String>,
}

/// A sign-in that waits for the browser.
pub struct SignIn {
    pub url: String,
    listener: TcpListener,
    redirect_uri: String,
    verifier: String,
    state: String,
}

pub struct Auth {
    file: PathBuf,
    client_id: String,
    client_secret: String,
    credentials: Mutex<Option<Credentials>>,
}

fn now_secs() -> i64 {
    crate::time::now_ms() / 1000
}

fn encode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

fn decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'%' if i + 2 < bytes.len() => {
                let hex = std::str::from_utf8(&bytes[i + 1..i + 3]).unwrap_or("");
                match u8::from_str_radix(hex, 16) {
                    Ok(v) => {
                        out.push(v);
                        i += 3;
                        continue;
                    }
                    Err(_) => out.push(b'%'),
                }
            }
            b'+' => out.push(b' '),
            b => out.push(b),
        }
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn query_param(query: &str, key: &str) -> Option<String> {
    query.split('&').find_map(|pair| {
        let (k, v) = pair.split_once('=')?;
        (k == key).then(|| decode(v))
    })
}

impl Auth {
    pub fn new(file: PathBuf, client_id: String, client_secret: String) -> Self {
        let credentials = std::fs::read_to_string(&file).ok().and_then(|s| serde_json::from_str(&s).ok());
        Self { file, client_id, client_secret, credentials: Mutex::new(credentials) }
    }

    pub fn signed_in(&self) -> bool {
        self.credentials.lock().unwrap().is_some()
    }

    pub fn sign_out(&self) -> Result<()> {
        *self.credentials.lock().unwrap() = None;
        if self.file.exists() {
            std::fs::remove_file(&self.file)?;
        }
        Ok(())
    }

    fn store(&self, credentials: Credentials) -> Result<()> {
        std::fs::write(&self.file, serde_json::to_string(&credentials)?)?;
        *self.credentials.lock().unwrap() = Some(credentials);
        Ok(())
    }

    pub fn start_sign_in(&self) -> Result<SignIn> {
        if self.client_id.is_empty() {
            bail!("this build has no Google client");
        }
        let listener = TcpListener::bind("127.0.0.1:0")?;
        let redirect_uri = format!("http://127.0.0.1:{}", listener.local_addr()?.port());
        let verifier = format!("{}{}", uuid::Uuid::new_v4().simple(), uuid::Uuid::new_v4().simple());
        let challenge = base64::engine::general_purpose::URL_SAFE_NO_PAD.encode(Sha256::digest(verifier.as_bytes()));
        let state = uuid::Uuid::new_v4().simple().to_string();
        let url = format!(
            "{AUTH_URL}?client_id={}&redirect_uri={}&response_type=code&scope={}\
             &code_challenge={challenge}&code_challenge_method=S256\
             &access_type=offline&prompt=consent&state={state}",
            encode(&self.client_id),
            encode(&redirect_uri),
            encode(SCOPE),
        );
        Ok(SignIn { url, listener, redirect_uri, verifier, state })
    }

    /// Waits up to five minutes for the browser to return with a code.
    pub fn finish_sign_in(&self, sign_in: SignIn) -> Result<()> {
        sign_in.listener.set_nonblocking(true)?;
        let deadline = Instant::now() + Duration::from_secs(300);
        let code = loop {
            if Instant::now() > deadline {
                bail!("the sign-in timed out");
            }
            let mut stream = match sign_in.listener.accept() {
                Ok((stream, _)) => stream,
                Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                    std::thread::sleep(Duration::from_millis(200));
                    continue;
                }
                Err(e) => return Err(e.into()),
            };
            stream.set_nonblocking(false)?;
            let mut line = String::new();
            BufReader::new(&stream).read_line(&mut line)?;
            let target = line.split_whitespace().nth(1).unwrap_or("");
            let query = target.split_once('?').map(|(_, q)| q).unwrap_or("");
            let code = query_param(query, "code");
            let error = query_param(query, "error");
            let body = if code.is_some() {
                "Signed in. You can close this tab and return to Lifelog."
            } else {
                "Sign-in did not finish. Return to Lifelog and try again."
            };
            let _ = write!(
                stream,
                "HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
                body.len()
            );
            if let Some(error) = error {
                bail!("sign-in refused: {error}");
            }
            if let Some(code) = code {
                if query_param(query, "state").as_deref() != Some(sign_in.state.as_str()) {
                    bail!("sign-in state does not match");
                }
                break code;
            }
        };
        let response: TokenResponse = ureq::post(TOKEN_URL)
            .send_form(&[
                ("grant_type", "authorization_code"),
                ("code", &code),
                ("redirect_uri", &sign_in.redirect_uri),
                ("client_id", &self.client_id),
                ("client_secret", &self.client_secret),
                ("code_verifier", &sign_in.verifier),
            ])?
            .into_json()?;
        let refresh_token = response
            .refresh_token
            .ok_or_else(|| anyhow!("Google did not return a refresh token"))?;
        self.store(Credentials {
            access_token: response.access_token,
            refresh_token,
            expires_at: now_secs() + response.expires_in,
        })
    }

    /// A valid access token. Refreshes it when it expires within a minute.
    pub fn access_token(&self) -> Result<String> {
        let current = self.credentials.lock().unwrap().clone().ok_or_else(|| anyhow!("not signed in"))?;
        if current.expires_at - 60 > now_secs() {
            return Ok(current.access_token);
        }
        let response: TokenResponse = ureq::post(TOKEN_URL)
            .send_form(&[
                ("grant_type", "refresh_token"),
                ("refresh_token", &current.refresh_token),
                ("client_id", &self.client_id),
                ("client_secret", &self.client_secret),
            ])?
            .into_json()?;
        let token = response.access_token.clone();
        self.store(Credentials {
            access_token: response.access_token,
            refresh_token: response.refresh_token.unwrap_or(current.refresh_token),
            expires_at: now_secs() + response.expires_in,
        })?;
        Ok(token)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_query_parameters() {
        let q = "state=abc&code=4%2F0Ab_x&scope=https%3A%2F%2Fwww.googleapis.com%2Fauth%2Fdrive";
        assert_eq!(query_param(q, "code").as_deref(), Some("4/0Ab_x"));
        assert_eq!(query_param(q, "scope").as_deref(), Some("https://www.googleapis.com/auth/drive"));
        assert_eq!(query_param(q, "error"), None);
    }

    #[test]
    fn encodes_url_values() {
        assert_eq!(encode("http://127.0.0.1:8080"), "http%3A%2F%2F127.0.0.1%3A8080");
    }
}
