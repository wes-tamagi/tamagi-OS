//! tamagi-launcher-plugin — native Rust pop-launcher extension for Tamagi OS.
//!
//! Replaces the resident Python/GTK4 `tamagi-menu --service` daemon (~50–70 MB
//! idle RAM) with a zero-idle-RAM `pop-launcher` plugin speaking JSON-lines
//! over stdin/stdout with `cosmic-launcher`.
//!
//! Reads `/usr/share/tamagi/actions.toml` (the single source of truth shared
//! with `tamagi ai ask`) and respects `pt`, `en`, `es`, `fr` translations.
//!
//! CLI inspection flags (compatible with `tamagi sys desktop menu`):
//!   tamagi-launcher-plugin --list   list available actions
//!   tamagi-launcher-plugin --json   export available actions as JSON

use std::env;
use std::fs;
use std::io::{self, BufRead, Write};
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

#[derive(Debug, Clone)]
struct Action {
    id: String,
    category: String,
    icon: String,
    title: String,
    subtitle: String,
    command: String,
    keywords: String,
    terminal: bool,
    confirm: bool,
}

fn detect_lang() -> &'static str {
    for var in ["TAMAGI_LANG", "LC_ALL", "LC_MESSAGES", "LANG"] {
        if let Ok(val) = env::var(var) {
            let low = val.trim().to_ascii_lowercase();
            if low.starts_with("pt") {
                return "pt";
            }
            if low.starts_with("es") {
                return "es";
            }
            if low.starts_with("fr") {
                return "fr";
            }
            if low.starts_with("en") {
                return "en";
            }
        }
    }
    "en"
}

fn is_executable(path: &Path) -> bool {
    fs::metadata(path)
        .map(|m| m.is_file() && (m.permissions().mode() & 0o111) != 0)
        .unwrap_or(false)
}

fn has_exec(name: &str) -> bool {
    if name.contains('/') {
        return is_executable(Path::new(name));
    }
    if name.starts_with("tamagi-") && is_executable(&PathBuf::from("/usr/libexec/tamagi").join(name)) {
        return true;
    }
    let path = env::var_os("PATH").unwrap_or_else(|| "/usr/local/bin:/usr/bin:/bin".into());
    env::split_paths(&path).any(|dir| is_executable(&dir.join(name)))
}

fn pick_lang<'a>(table: Option<&'a toml::Table>, lang: &str) -> String {
    let Some(t) = table else {
        return String::new();
    };
    for key in [lang, "en", "pt"] {
        if let Some(s) = t.get(key).and_then(toml::Value::as_str) {
            if !s.is_empty() {
                return s.to_string();
            }
        }
    }
    String::new()
}

fn load_actions(path: &Path, lang: &str) -> Vec<Action> {
    let Ok(text) = fs::read_to_string(path) else {
        return Vec::new();
    };
    let Ok(root) = text.parse::<toml::Table>() else {
        return Vec::new();
    };
    let Some(list) = root.get("action").and_then(toml::Value::as_array) else {
        return Vec::new();
    };

    let mut out = Vec::with_capacity(list.len());
    for entry in list {
        let Some(tbl) = entry.as_table() else {
            continue;
        };
        if let Some(req) = tbl.get("try_exec").and_then(toml::Value::as_str) {
            if !req.is_empty() && !has_exec(req) {
                continue;
            }
        }
        let id = tbl.get("id").and_then(toml::Value::as_str).unwrap_or("").to_string();
        let command = tbl.get("command").and_then(toml::Value::as_str).unwrap_or("").to_string();
        if id.is_empty() || command.is_empty() {
            continue;
        }
        let category = tbl.get("category").and_then(toml::Value::as_str).unwrap_or("system").to_string();
        let icon = tbl.get("icon").and_then(toml::Value::as_str).unwrap_or("tamagi-menu").to_string();
        let keywords = tbl.get("keywords").and_then(toml::Value::as_str).unwrap_or("").to_string();
        let terminal = tbl.get("terminal").and_then(toml::Value::as_bool).unwrap_or(false);
        let confirm = tbl.get("confirm").and_then(toml::Value::as_bool).unwrap_or(false);
        let title = pick_lang(tbl.get("title").and_then(toml::Value::as_table), lang);
        let subtitle = pick_lang(tbl.get("subtitle").and_then(toml::Value::as_table), lang);
        out.push(Action {
            id,
            category,
            icon,
            title: if title.is_empty() { command.clone() } else { title },
            subtitle,
            command,
            keywords,
            terminal,
            confirm,
        });
    }
    out
}

fn json_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn json_unescape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            match chars.next() {
                Some('"') => out.push('"'),
                Some('\\') => out.push('\\'),
                Some('/') => out.push('/'),
                Some('n') => out.push('\n'),
                Some('r') => out.push('\r'),
                Some('t') => out.push('\t'),
                Some(other) => {
                    out.push('\\');
                    out.push(other);
                }
                None => break,
            }
        } else {
            out.push(c);
        }
    }
    out
}

#[derive(Debug, PartialEq, Eq)]
enum Request {
    Search(String),
    Activate(u32),
    Exit,
    Ignore,
}

fn parse_request(line: &str) -> Request {
    let s = line.trim();
    if s == "\"Exit\"" {
        return Request::Exit;
    }
    if let Some(rest) = s.strip_prefix("{\"Search\":") {
        if let Some(inner) = rest.trim().strip_suffix('}') {
            let inner = inner.trim();
            if inner.starts_with('"') && inner.ends_with('"') && inner.len() >= 2 {
                return Request::Search(json_unescape(&inner[1..inner.len() - 1]));
            }
        }
    }
    if let Some(rest) = s.strip_prefix("{\"Activate\":") {
        if let Some(num) = rest.trim().strip_suffix('}') {
            if let Ok(id) = num.trim().parse::<u32>() {
                return Request::Activate(id);
            }
        }
    }
    Request::Ignore
}

fn strip_prefix_query(raw: &str) -> &str {
    let q = raw.trim();
    if let Some(rest) = q.strip_prefix("tamagi ") {
        return rest.trim();
    }
    if let Some(rest) = q.strip_prefix("t ") {
        return rest.trim();
    }
    if q == "t" || q == "tamagi" {
        return "";
    }
    q
}

fn score_action(a: &Action, query: &str) -> Option<u32> {
    if query.is_empty() {
        return Some(1);
    }
    let title = a.title.to_lowercase();
    let sub = a.subtitle.to_lowercase();
    let kw = a.keywords.to_lowercase();
    let id = a.id.to_lowercase();
    let cat = a.category.to_lowercase();
    let cmd = a.command.to_lowercase();

    let mut total = 0u32;
    for token in query.to_lowercase().split_whitespace() {
        let pts = if title.starts_with(token) {
            100
        } else if title.contains(token) {
            70
        } else if id.contains(token) || cat == token {
            55
        } else if kw.contains(token) {
            40
        } else if sub.contains(token) || cmd.contains(token) {
            25
        } else {
            return None;
        };
        total += pts;
    }
    Some(total)
}

fn search_matches(actions: &[Action], raw_query: &str, limit: usize) -> Vec<usize> {
    let q = strip_prefix_query(raw_query);
    let mut hits: Vec<(u32, usize)> = actions
        .iter()
        .enumerate()
        .filter_map(|(i, a)| score_action(a, q).map(|s| (s, i)))
        .collect();
    hits.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
    hits.into_iter().take(limit).map(|(_, i)| i).collect()
}

fn format_append(id: u32, a: &Action) -> String {
    let kws: Vec<String> = a
        .keywords
        .split_whitespace()
        .map(json_escape)
        .collect();
    format!(
        "{{\"Append\":{{\"id\":{id},\"name\":{},\"description\":{},\"keywords\":[{}],\"icon\":{{\"Name\":{}}}}}}}",
        json_escape(&a.title),
        json_escape(&a.subtitle),
        kws.join(","),
        json_escape(&a.icon),
    )
}

fn shell_quote(s: &str) -> String {
    format!("'{}'", s.replace('\'', "'\\''"))
}

fn activate_action(a: &Action) {
    let cmd_str = if a.confirm {
        let prompt = shell_quote(&a.title);
        format!("gum confirm {prompt} && {}", a.command)
    } else {
        a.command.clone()
    };

    if a.terminal || a.confirm {
        let _ = Command::new("/usr/libexec/tamagi/popup")
            .args(["bash", "-lc", &cmd_str])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
    } else {
        let _ = Command::new("bash")
            .args(["-lc", &cmd_str])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
    }
}

fn print_json_list(actions: &[Action]) {
    let mut out = String::from("[\n");
    for (i, a) in actions.iter().enumerate() {
        if i > 0 {
            out.push_str(",\n");
        }
        out.push_str(&format!(
            "  {{\"id\":{},\"category\":{},\"title\":{},\"subtitle\":{},\"command\":{},\"icon\":{}}}",
            json_escape(&a.id),
            json_escape(&a.category),
            json_escape(&a.title),
            json_escape(&a.subtitle),
            json_escape(&a.command),
            json_escape(&a.icon),
        ));
    }
    out.push_str("\n]\n");
    print!("{out}");
}

fn main() {
    let actions_path = env::var_os("TAMAGI_ACTIONS")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/usr/share/tamagi/actions.toml"));
    let lang = detect_lang();
    let actions = load_actions(&actions_path, lang);

    let args: Vec<String> = env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("--list") => {
            for a in &actions {
                println!("{}  {}", a.id, a.title);
            }
            return;
        }
        Some("--json") => {
            print_json_list(&actions);
            return;
        }
        Some("-h" | "--help") => {
            println!("tamagi-launcher-plugin — native pop-launcher plugin for Tamagi actions.toml");
            println!("  (no args)   run pop-launcher JSON-lines protocol on stdin/stdout");
            println!("  --list      list available actions");
            println!("  --json      export available actions as JSON");
            return;
        }
        _ => {}
    }

    let stdin = io::stdin();
    let mut stdout = io::stdout().lock();
    for line in stdin.lock().lines() {
        let Ok(line) = line else { break };
        match parse_request(&line) {
            Request::Search(query) => {
                for idx in search_matches(&actions, &query, 12) {
                    let _ = writeln!(stdout, "{}", format_append(idx as u32, &actions[idx]));
                }
                let _ = writeln!(stdout, "\"Finished\"");
                let _ = stdout.flush();
            }
            Request::Activate(idx) => {
                if let Some(action) = actions.get(idx as usize) {
                    activate_action(action);
                }
                let _ = writeln!(stdout, "\"Close\"");
                let _ = stdout.flush();
            }
            Request::Exit => break,
            Request::Ignore => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_actions() -> Vec<Action> {
        vec![
            Action {
                id: "ai.setup".into(),
                category: "ai".into(),
                icon: "applications-science-symbolic".into(),
                title: "Set up local AI model".into(),
                subtitle: "Pick and download a llama.cpp model".into(),
                command: "tamagi ai setup".into(),
                keywords: "ai ia llama model".into(),
                terminal: true,
                confirm: false,
            },
            Action {
                id: "system.dns".into(),
                category: "system".into(),
                icon: "network-workgroup-symbolic".into(),
                title: "Change DNS resolver".into(),
                subtitle: "Cloudflare, Google, Quad9, OpenDNS".into(),
                command: "tamagi sys dns gui".into(),
                keywords: "dns resolver cloudflare quad9".into(),
                terminal: false,
                confirm: false,
            },
        ]
    }

    #[test]
    fn parses_pop_launcher_requests() {
        assert_eq!(parse_request(r#"{"Search":"t dns"}"#), Request::Search("t dns".into()));
        assert_eq!(parse_request(r#"{"Activate":3}"#), Request::Activate(3));
        assert_eq!(parse_request(r#""Exit""#), Request::Exit);
        assert_eq!(parse_request(r#"{"Interrupt":null}"#), Request::Ignore);
    }

    #[test]
    fn strips_prefix_and_ranks_matches() {
        let actions = sample_actions();
        assert_eq!(strip_prefix_query("t dns"), "dns");
        assert_eq!(strip_prefix_query("tamagi ai"), "ai");
        assert_eq!(strip_prefix_query("t"), "");
        assert_eq!(search_matches(&actions, "t dns", 10), vec![1]);
        assert_eq!(search_matches(&actions, "t llama", 10), vec![0]);
        assert_eq!(search_matches(&actions, "t ", 10), vec![0, 1]);
    }

    #[test]
    fn formats_append_json() {
        let actions = sample_actions();
        let line = format_append(0, &actions[0]);
        assert!(line.starts_with(r#"{"Append":{"id":0,"name":"Set up local AI model""#));
        assert!(line.contains(r#""icon":{"Name":"applications-science-symbolic"}"#));
    }
}
