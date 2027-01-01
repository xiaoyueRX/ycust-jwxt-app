use anyhow::{anyhow, Context, Result};
use base64::{engine::general_purpose::STANDARD as B64, Engine};
use encoding_rs::GB18030;
use reqwest::blocking::Client;
use reqwest::cookie::Jar;
use reqwest::header::{HeaderMap, HeaderValue, REFERER, USER_AGENT};
use reqwest::Url;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

pub const BASE: &str = "http://jw.ycust.com/yckjxy_jsxsd";
const UA: &str = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

#[derive(Debug, Default, Serialize, Deserialize)]
pub struct SavedSession {
    pub user: Option<String>,
    pub cookies: HashMap<String, String>,
}

pub struct JwClient {
    pub http: Client,
    pub jar: Arc<Jar>,
    pub user: Option<String>,
}

pub fn session_path() -> PathBuf {
    let base = dirs::config_dir().unwrap_or_else(|| PathBuf::from("."));
    base.join("ycust-jw").join("session.json")
}

pub fn decode_html(bytes: &[u8]) -> String {
    if let Ok(s) = std::str::from_utf8(bytes) {
        return s.to_string();
    }
    let (cow, _, _) = GB18030.decode(bytes);
    cow.into_owned()
}

impl JwClient {
    pub fn new(load_saved: bool) -> Result<Self> {
        let jar = Arc::new(Jar::default());
        let mut user = None;

        if load_saved {
            let p = session_path();
            if let Ok(raw) = fs::read_to_string(&p) {
                if let Ok(saved) = serde_json::from_str::<SavedSession>(&raw) {
                    user = saved.user;
                    if let Ok(url) = Url::parse(BASE) {
                        for (k, v) in saved.cookies {
                            let header = format!("{k}={v}; Path=/");
                            jar.add_cookie_str(&header, &url);
                        }
                    }
                }
            }
        }

        let mut headers = HeaderMap::new();
        headers.insert(USER_AGENT, HeaderValue::from_static(UA));

        let http = Client::builder()
            .cookie_provider(jar.clone())
            .default_headers(headers)
            .timeout(Duration::from_secs(25))
            .connect_timeout(Duration::from_secs(10))
            .build()?;

        Ok(Self { http, jar, user })
    }

    pub fn save_session(&self) -> Result<()> {
        let p = session_path();
        if let Some(parent) = p.parent() {
            fs::create_dir_all(parent)?;
        }
        let mut cookies = HashMap::new();
        if let Ok(url) = Url::parse(BASE) {
            if let Some(hv) = reqwest::cookie::CookieStore::cookies(&*self.jar, &url) {
                if let Ok(s) = hv.to_str() {
                    for part in s.split(';') {
                        if let Some((k, v)) = part.trim().split_once('=') {
                            cookies.insert(k.trim().to_string(), v.trim().to_string());
                        }
                    }
                }
            }
        }
        let data = SavedSession {
            user: self.user.clone(),
            cookies,
        };
        let json = serde_json::to_string_pretty(&data)?;
        fs::write(&p, json)?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = fs::set_permissions(&p, fs::Permissions::from_mode(0o600));
        }
        Ok(())
    }

    pub fn full_url(path: &str) -> String {
        if path.starts_with("http://") || path.starts_with("https://") {
            path.to_string()
        } else if path.starts_with("/yckjxy_jsxsd") {
            format!("http://jw.ycust.com{path}")
        } else if path.starts_with('/') {
            format!("{BASE}{path}")
        } else {
            format!("{BASE}/{path}")
        }
    }

    pub fn get_text(&self, path: &str) -> Result<String> {
        self.get_text_with_referer(path, None)
    }

    pub fn get_text_with_referer(&self, path: &str, referer: Option<&str>) -> Result<String> {
        let url = Self::full_url(path);
        let mut last_err = None;
        for attempt in 0..3 {
            let mut req = self.http.get(&url);
            if let Some(r) = referer {
                req = req.header(REFERER, Self::full_url(r));
            }
            match req.send() {
                Ok(resp) => {
                    let bytes = resp.bytes()?;
                    return Ok(decode_html(&bytes));
                }
                Err(e) => {
                    last_err = Some(e);
                    if attempt < 2 {
                        std::thread::sleep(Duration::from_millis(400));
                    }
                }
            }
        }
        Err(anyhow!("GET {} failed: {:?}", path, last_err))
    }

    pub fn post_form(&self, path: &str, form: &[(&str, &str)], referer: Option<&str>) -> Result<String> {
        let url = Self::full_url(path);
        let mut last_err = None;
        for attempt in 0..3 {
            let mut req = self.http.post(&url).form(form);
            if let Some(r) = referer {
                req = req.header(REFERER, Self::full_url(r));
            }
            match req.send() {
                Ok(resp) => {
                    let bytes = resp.bytes()?;
                    return Ok(decode_html(&bytes));
                }
                Err(e) => {
                    last_err = Some(e);
                    if attempt < 2 {
                        std::thread::sleep(Duration::from_millis(400));
                    }
                }
            }
        }
        Err(anyhow!("POST {} failed: {:?}", path, last_err))
    }

    pub fn post_form_owned(&self, path: &str, form: &[(String, String)], referer: Option<&str>) -> Result<String> {
        let url = Self::full_url(path);
        let mut req = self.http.post(&url).form(form);
        if let Some(r) = referer {
            req = req.header(REFERER, Self::full_url(r));
        }
        let resp = req.send().with_context(|| format!("POST {path}"))?;
        let bytes = resp.bytes()?;
        Ok(decode_html(&bytes))
    }

    pub fn login(&mut self, user: &str, pwd: &str) -> Result<()> {
        let _ = self.get_text("/")?;
        let encoded = format!("{}%%%{}", B64.encode(user.as_bytes()), B64.encode(pwd.as_bytes()));
        let html = self.post_form(
            "/xk/LoginToXk",
            &[("encoded", &encoded), ("jzmmid", "1")],
            Some("/"),
        )?;
        if html.contains("学生个人中心") || self.is_alive()? {
            self.user = Some(user.to_string());
            self.save_session()?;
            Ok(())
        } else {
            Err(anyhow!("登录失败：请检查学号或密码是否正确"))
        }
    }

    pub fn is_alive(&self) -> Result<bool> {
        let html = self.get_text("/framework/xsMain.jsp")?;
        Ok(html.contains("学生个人中心"))
    }

    pub fn keepalive(&self) -> Result<usize> {
        let html = self.get_text("/framework/blankPage.jsp")?;
        Ok(html.len())
    }
}
