//! tamagi-launcher-plugin — Tamagi Launcher, a pop-launcher plugin for COSMIC.
//!
//! Only a launcher: one plugin among COSMIC's launcher options, no panel or bar
//! code. It speaks pop-launcher's JSON-lines protocol on stdin/stdout and keeps
//! no resident process of its own.
//!
//! Queries:
//!   <words>            strong matches among Tamagi actions, without any prefix (max 3)
//!   t <words>          every matching Tamagi action (also `tamagi <words>`)
//!   ia <question>      ask the local AI (llama.cpp on 127.0.0.1, never the cloud)
//!                      through `tamagi ai ask --local`; also `ai <question>`
//!
//! Actions come from `/usr/share/tamagi/actions.toml` (shared with `tamagi ai ask`),
//! in `pt`, `en`, `es` and `fr`. Without that file (outside Tamagi) the plugin
//! offers only the local-AI entry, and only when the `tamagi` command exists.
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

/// What the user typed, as the plugin reads it.
#[derive(Debug, PartialEq, Eq)]
enum Query<'a> {
    /// `t …` / `tamagi …`: every matching action.
    All(&'a str),
    /// `ia …` / `ai …`: a question for the local AI (the rest also searches actions).
    Ask(&'a str),
    /// No prefix: only strong action matches, so app results are not crowded out.
    Free(&'a str),
}

fn parse_query(raw: &str) -> Query<'_> {
    let q = raw.trim_start();
    for (prefix, ask) in [("tamagi ", false), ("t ", false), ("ia ", true), ("ai ", true)] {
        if let Some(rest) = q.strip_prefix(prefix) {
            let rest = rest.trim();
            return if ask { Query::Ask(rest) } else { Query::All(rest) };
        }
    }
    match q.trim() {
        "t" | "tamagi" => Query::All(""),
        "ia" | "ai" => Query::Ask(""),
        other => Query::Free(other),
    }
}

#[cfg(test)]
fn strip_prefix_query(raw: &str) -> &str {
    match parse_query(raw) {
        Query::All(q) | Query::Ask(q) | Query::Free(q) => q,
    }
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

#[cfg(test)]
fn search_matches(actions: &[Action], raw_query: &str, limit: usize) -> Vec<usize> {
    rank(actions, strip_prefix_query(raw_query), limit)
}

/// Ranks actions for an already-stripped query (no prefix handling here).
fn rank(actions: &[Action], q: &str, limit: usize) -> Vec<usize> {
    let mut hits: Vec<(u32, usize)> = actions
        .iter()
        .enumerate()
        .filter_map(|(i, a)| score_action(a, q).map(|s| (s, i)))
        .collect();
    hits.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
    hits.into_iter().take(limit).map(|(_, i)| i).collect()
}

/// Without a prefix the plugin answers every search next to the app results,
/// so it only returns strong matches: at least 3 characters, and every word
/// matching a title, id or category (score >= 55 per word), at most 3 results.
fn free_matches(actions: &[Action], q: &str) -> Vec<usize> {
    let words = q.split_whitespace().count() as u32;
    if q.chars().count() < 3 || words == 0 {
        return Vec::new();
    }
    let mut hits: Vec<(u32, usize)> = actions
        .iter()
        .enumerate()
        .filter_map(|(i, a)| score_action(a, q).filter(|s| *s >= 55 * words).map(|s| (s, i)))
        .collect();
    hits.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp(&b.1)));
    hits.into_iter().take(3).map(|(_, i)| i).collect()
}

/// One row of the launcher's answer.
#[derive(Debug, PartialEq, Eq)]
enum Item {
    Action(usize),
    Ask(String),
}

fn results(actions: &[Action], raw_query: &str, can_ask: bool) -> Vec<Item> {
    match parse_query(raw_query) {
        Query::All(q) => rank(actions, q, 12).into_iter().map(Item::Action).collect(),
        Query::Free(q) => free_matches(actions, q).into_iter().map(Item::Action).collect(),
        Query::Ask(q) => {
            let mut out = Vec::new();
            if can_ask && !q.is_empty() {
                out.push(Item::Ask(q.to_string()));
            }
            // "ia setup" still finds the AI actions under the question.
            let words = if q.is_empty() { "ai".to_string() } else { format!("ai {q}") };
            out.extend(rank(actions, &words, 5).into_iter().map(Item::Action));
            out
        }
    }
}

/// Text of the local-AI row, in the plugin's languages.
fn ask_texts(lang: &str) -> (&'static str, &'static str) {
    match lang {
        "pt" => ("Perguntar à IA local", "roda neste computador (llama.cpp); nada sai da máquina"),
        "es" => ("Preguntar a la IA local", "se ejecuta en este equipo (llama.cpp); nada sale de la máquina"),
        "fr" => ("Demander à l'IA locale", "s'exécute sur cet ordinateur (llama.cpp) ; rien ne quitte la machine"),
        _ => ("Ask the local AI", "runs on this computer (llama.cpp); nothing leaves the machine"),
    }
}

fn format_ask(id: u32, question: &str, lang: &str) -> String {
    let (title, note) = ask_texts(lang);
    format!(
        "{{\"Append\":{{\"id\":{id},\"name\":{},\"description\":{},\"keywords\":[],\"icon\":{{\"Name\":\"tamagi-agent\"}}}}}}",
        json_escape(&format!("{title}: {question}")),
        json_escape(note),
    )
}

/// The question goes to the terminal as an argument ("$1"), never pasted into
/// the shell text, so quotes or `$(…)` in it are just words.
const ASK_SCRIPT: &str = r#"tamagi ai ask --local -- "$1"
echo
msg="press any key to close"
if [ -r /usr/libexec/tamagi/i18n ]; then . /usr/libexec/tamagi/i18n && msg=$(t "press any key to close"); fi
read -rsn1 -p "  ($msg)""#;

fn ask_local_ai(question: &str) {
    let mut cmd = if is_executable(Path::new("/usr/libexec/tamagi/popup")) {
        let mut c = Command::new("/usr/libexec/tamagi/popup");
        c.args(["--title", "Tamagi AI"]);
        c
    } else {
        let mut c = Command::new("foot");
        c.args(["--title", "Tamagi AI", "--"]);
        c
    };
    let _ = cmd
        .args(["bash", "-lc", ASK_SCRIPT, "bash", question])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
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
            println!("tamagi-launcher-plugin — Tamagi Launcher, a pop-launcher plugin for COSMIC");
            println!("  (no args)   run pop-launcher JSON-lines protocol on stdin/stdout");
            println!("  --list      list available actions");
            println!("  --json      export available actions as JSON");
            println!("queries: <words> (strong matches) · t <words> (all actions) · ia <question> (local AI)");
            return;
        }
        _ => {}
    }

    // The local-AI row needs Tamagi's agent; TAMAGI_LAUNCHER_ASK=0 turns it off.
    let can_ask = env::var("TAMAGI_LAUNCHER_ASK").map(|v| v != "0").unwrap_or(true) && has_exec("tamagi");
    let ask_id = actions.len() as u32;
    let mut last_question = String::new();

    let stdin = io::stdin();
    let mut stdout = io::stdout().lock();
    for line in stdin.lock().lines() {
        let Ok(line) = line else { break };
        match parse_request(&line) {
            Request::Search(query) => {
                for item in results(&actions, &query, can_ask) {
                    let row = match item {
                        Item::Action(idx) => format_append(idx as u32, &actions[idx]),
                        Item::Ask(question) => {
                            let row = format_ask(ask_id, &question, lang);
                            last_question = question;
                            row
                        }
                    };
                    let _ = writeln!(stdout, "{row}");
                }
                let _ = writeln!(stdout, "\"Finished\"");
                let _ = stdout.flush();
            }
            Request::Activate(idx) => {
                if idx == ask_id && !last_question.is_empty() {
                    ask_local_ai(&last_question);
                } else if let Some(action) = actions.get(idx as usize) {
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
    fn reads_prefixes() {
        assert_eq!(parse_query("t dns"), Query::All("dns"));
        assert_eq!(parse_query("tamagi"), Query::All(""));
        assert_eq!(parse_query("ia quanto de RAM eu tenho?"), Query::Ask("quanto de RAM eu tenho?"));
        assert_eq!(parse_query("ai why is wifi slow"), Query::Ask("why is wifi slow"));
        assert_eq!(parse_query("ia"), Query::Ask(""));
        assert_eq!(parse_query("dns"), Query::Free("dns"));
        // "terminal" and "aide" are words, not prefixes.
        assert_eq!(parse_query("terminal"), Query::Free("terminal"));
        assert_eq!(parse_query("aide"), Query::Free("aide"));
    }

    #[test]
    fn free_search_is_strict() {
        let actions = sample_actions();
        // A strong title/id match comes back without the prefix...
        assert_eq!(results(&actions, "dns", true), vec![Item::Action(1)]);
        // ...but weak keyword-only matches and very short queries do not.
        assert!(results(&actions, "quad9", true).is_empty());
        assert!(results(&actions, "dn", true).is_empty());
        // With the prefix, the keyword match is shown.
        assert_eq!(results(&actions, "t quad9", true), vec![Item::Action(1)]);
        // A prefix word after "t " is a search word, not a second prefix.
        assert_eq!(results(&actions, "t ia", true), vec![Item::Action(0)]);
    }

    #[test]
    fn ask_row_comes_first_and_only_when_allowed() {
        let actions = sample_actions();
        let r = results(&actions, "ia how much RAM do I have", true);
        assert_eq!(r, vec![Item::Ask("how much RAM do I have".into())]);
        assert!(results(&actions, "ia how much RAM do I have", false).is_empty());
        // "ia setup" asks and also finds the AI action.
        assert_eq!(results(&actions, "ia setup", true), vec![Item::Ask("setup".into()), Item::Action(0)]);
        // An empty question lists the AI actions only.
        assert_eq!(results(&actions, "ia ", true), vec![Item::Action(0)]);
        let row = format_ask(9, "quanto de \"RAM\"?", "pt");
        assert!(row.starts_with(r#"{"Append":{"id":9,"name":"Perguntar à IA local: quanto de \"RAM\"?""#));
    }

    #[test]
    fn ask_script_passes_the_question_as_an_argument() {
        assert!(ASK_SCRIPT.contains(r#"tamagi ai ask --local -- "$1""#));
        assert!(!ASK_SCRIPT.contains("{}"));
    }

    #[test]
    fn formats_append_json() {
        let actions = sample_actions();
        let line = format_append(0, &actions[0]);
        assert!(line.starts_with(r#"{"Append":{"id":0,"name":"Set up local AI model""#));
        assert!(line.contains(r#""icon":{"Name":"applications-science-symbolic"}"#));
    }
}
