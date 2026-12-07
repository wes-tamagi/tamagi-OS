//! The installer of the live media (`tamagi-welcome --install`) as a state
//! machine with no toolkit in it: Welcome (language, edition) → Account and
//! region → Disk and encryption → Review → Installing → Done. The window
//! (`qml/Installer.qml`, through `installer_qobject`) sends actions and draws
//! `state_json`; what has to run outside (looking at a disk, the
//! installation, a reboot) comes back as an `Effect`.
//!
//! Like the installer of openSUSE Aeon: a few questions, then the disk, and
//! nothing is touched before the review is confirmed. The work is done by
//! `/usr/libexec/tamagi-install` (see `setup` for the answers it gets).

use crate::i18n::{self, tr};
use crate::json::Json;
use crate::setup::{self, check_username, default_keyboard, default_timezone, filter_zones, format_bytes, suggest_username, Answers, Disk, ExtraDisksMount, Found, TpmMode, KEYBOARDS, LANGS, MIN_DISK_PASSWORD, MIN_TPM_PIN};
use crate::setup_system::{self as sys, Event};

const LOG_LINES: usize = 400;
/// Zones listed at once on the time zone list (the search narrows them).
const ZONES_SHOWN: usize = 120;
/// Files with secrets in the work directory: never left behind.
const SECRET_FILES: [&str; 4] = ["luks.key", "existing-luks.key", "tpm.pin", "answers"];

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Page {
    Welcome,
    /// Keyboard, time zone and the account, side by side.
    Region,
    /// The disk and how it is protected (encryption, TPM, PIN), side by side.
    Disk,
    Review,
    Installing,
    Done,
}

const PAGES: [Page; 6] = [Page::Welcome, Page::Region, Page::Disk, Page::Review, Page::Installing, Page::Done];
/// Steps shown to the person: installing and done are the same last step.
pub const STEPS: usize = 5;

impl Page {
    pub fn label(self) -> &'static str {
        match self {
            Page::Welcome => "Welcome",
            Page::Region => "Account and region",
            Page::Disk => "Disk and encryption",
            Page::Review => "Review",
            Page::Installing => "Installing",
            Page::Done => "Done",
        }
    }

    fn id(self) -> &'static str {
        match self {
            Page::Welcome => "welcome",
            Page::Region => "region",
            Page::Disk => "disk",
            Page::Review => "review",
            Page::Installing => "installing",
            Page::Done => "done",
        }
    }
}

/// What the window has to do after an action.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Effect {
    /// Look for a Tamagi home folder on the disk (in the background); with a
    /// key file, the old encrypted partition is opened with it.
    Detect { path: String, keyfile: Option<String> },
    /// Run the installation (in the background).
    Install { disk: String, answers: String, log: String },
    /// The password fields of the window must be emptied.
    ClearSecrets,
    Quit,
    Reboot,
}

/// What the machine it runs on is like (read once; the tests make their own).
#[derive(Debug, Clone)]
pub struct Machine {
    pub edition: String,
    pub default_lang: String,
    pub zones: Vec<String>,
    pub disks: Vec<Disk>,
    pub tpm_present: bool,
    pub uefi: bool,
    pub secure_boot: bool,
}

impl Machine {
    pub fn detect() -> Self {
        let default_lang = std::fs::read_to_string("/usr/share/tamagi/default-lang").ok().map(|s| s.trim().to_string()).unwrap_or_else(|| i18n::lang().to_string());
        Machine {
            edition: sys::edition(),
            default_lang,
            zones: sys::timezones(),
            disks: sys::disks(),
            tpm_present: sys::has_tpm2(),
            uefi: sys::uefi(),
            secure_boot: sys::secure_boot(),
        }
    }
}

pub struct Installer {
    machine: Machine,
    edition: String,
    page: Page,
    lang: usize,
    keyboard: usize,
    keyboard_touched: bool,
    zone: usize,
    zone_touched: bool,
    zone_query: String,
    fullname: String,
    user: String,
    user_touched: bool,
    pass1: String,
    pass2: String,
    student_user: String,
    skl_homepage: String,
    encrypt: bool,
    luks1: String,
    luks2: String,
    tpm: TpmMode,
    pin1: String,
    pin2: String,
    disk: Option<usize>,
    detecting: bool,
    found: Option<Found>,
    old_luks: String,
    unlock_error: bool,
    keep: bool,
    extra_disks_mount: ExtraDisksMount,
    error: Option<String>,
    // Installing
    progress: u8,
    stage: String,
    log: Vec<String>,
    result: Option<i32>,
}

impl Installer {
    /// The installer at its first page; the effects to run right away (a
    /// single disk that fits is chosen, and looked at, already).
    pub fn new(machine: Machine) -> (Self, Vec<Effect>) {
        let lang = LANGS.iter().position(|(code, _, _)| *code == machine.default_lang).unwrap_or(0);
        i18n::set_lang(LANGS[lang].0);
        let zone = machine.zones.iter().position(|z| z == default_timezone(LANGS[lang].0)).unwrap_or(0);
        let mut app = Installer {
            edition: machine.edition.clone(),
            page: Page::Welcome,
            lang,
            keyboard: default_keyboard(LANGS[lang].0),
            keyboard_touched: false,
            zone,
            zone_touched: false,
            zone_query: String::new(),
            fullname: String::new(),
            user: String::new(),
            user_touched: false,
            pass1: String::new(),
            pass2: String::new(),
            student_user: "aluno".into(),
            skl_homepage: "https://classroom.google.com".into(),
            encrypt: false,
            luks1: String::new(),
            luks2: String::new(),
            tpm: TpmMode::Pin,
            pin1: String::new(),
            pin2: String::new(),
            disk: None,
            detecting: false,
            found: None,
            old_luks: String::new(),
            unlock_error: false,
            keep: false,
            extra_disks_mount: ExtraDisksMount::RunMedia,
            error: None,
            progress: 0,
            stage: String::new(),
            log: Vec::new(),
            result: None,
            machine,
        };
        let mut effects = Vec::new();
        let fitting: Vec<usize> = app.machine.disks.iter().enumerate().filter(|(_, d)| d.big_enough()).map(|(i, _)| i).collect();
        if let [only] = fitting[..] {
            effects.extend(app.select_disk(only));
        }
        (app, effects)
    }

    fn lang_code(&self) -> &'static str {
        LANGS[self.lang].0
    }

    fn is_skl(&self) -> bool {
        self.edition == "skl"
    }

    fn edition_name(&self) -> &'static str {
        match self.edition.as_str() {
            "skl" => "SKL",
            _ => "Tamagi-DxAI",
        }
    }

    pub fn title(&self) -> String {
        format!("{} — {}", tr("Install Tamagi"), self.edition_name())
    }

    fn selected_disk(&self) -> Option<&Disk> {
        self.disk.and_then(|i| self.machine.disks.get(i))
    }

    /// Other internal disks besides the one chosen for the installation.
    fn other_disks(&self) -> Vec<&Disk> {
        let Some(selected) = self.disk else { return Vec::new() };
        self.machine.disks.iter().enumerate().filter(|(i, d)| *i != selected && !d.removable).map(|(_, d)| d).collect()
    }

    fn keeping(&self) -> Option<&Found> {
        self.found.as_ref().filter(|f| self.keep && f.preservable())
    }

    /// An encrypted home folder is kept: it keeps its own password.
    fn keeping_luks(&self) -> bool {
        self.keeping().is_some_and(|f| f.get("PRESERVE_LUKS") == "1")
    }

    /// A home folder without encryption is kept: encrypting would erase it.
    fn keeping_plain(&self) -> bool {
        self.keeping().is_some() && !self.keeping_luks()
    }

    /// A new disk password is asked (the disk is erased and encrypted).
    fn new_encryption(&self) -> bool {
        self.encrypt && self.keeping().is_none()
    }

    /// The disk ends up encrypted: a new password, or an encrypted home kept.
    fn encrypted(&self) -> bool {
        self.keeping_luks() || self.new_encryption()
    }

    /// How the disk will open: no TPM chip or no encryption, the password.
    fn tpm_mode(&self) -> TpmMode {
        if self.machine.tpm_present && self.encrypted() {
            self.tpm
        } else {
            TpmMode::Off
        }
    }

    fn push_log(&mut self, line: String) {
        if self.log.len() >= LOG_LINES {
            self.log.remove(0);
        }
        self.log.push(line);
    }

    /// Empties every secret, in memory and on disk.
    pub fn forget_secrets(&mut self) {
        for secret in [&mut self.pass1, &mut self.pass2, &mut self.luks1, &mut self.luks2, &mut self.old_luks, &mut self.pin1, &mut self.pin2] {
            secret.clear();
        }
        remove_secret_files();
    }

    fn select_disk(&mut self, index: usize) -> Vec<Effect> {
        let Some(disk) = self.machine.disks.get(index).cloned() else { return Vec::new() };
        if self.disk == Some(index) {
            return Vec::new();
        }
        self.disk = Some(index);
        self.found = None;
        self.keep = false;
        self.old_luks.clear();
        // The password of another disk's encrypted partition goes too.
        let _ = std::fs::remove_file(sys::work_dir().join("existing-luks.key"));
        self.unlock_error = false;
        self.error = None;
        if !disk.big_enough() {
            return Vec::new();
        }
        self.detecting = true;
        vec![Effect::Detect { path: disk.path, keyfile: None }]
    }

    /// What looking at a disk found (`code` 2: the password of its
    /// encrypted partition was wrong).
    pub fn detected(&mut self, path: &str, found: Found, code: i32) {
        if !self.selected_disk().is_some_and(|d| d.path == path) {
            return;
        }
        self.detecting = false;
        self.unlock_error = code == 2;
        if code == 2 {
            // The old found (locked) stays: the password can be typed again.
            return;
        }
        self.keep = found.preservable();
        if self.keep && !self.user_touched && self.user.is_empty() {
            if let Some(first_user) = found.first_user() {
                if check_username(first_user, sys::user_taken).is_ok() {
                    self.user = first_user.to_string();
                }
            }
        }
        self.found = Some(found);
    }

    /// A line or the end of the installation.
    pub fn event(&mut self, event: Event) -> Vec<Effect> {
        match event {
            Event::Line(line) => {
                if let Some((value, message)) = setup::parse_progress(&line) {
                    self.progress = value;
                    if !message.is_empty() {
                        self.stage = message;
                    }
                } else {
                    self.push_log(line);
                }
                Vec::new()
            }
            Event::Ended(code) => {
                self.result = Some(code);
                self.forget_secrets();
                self.page = Page::Done;
                vec![Effect::ClearSecrets]
            }
        }
    }

    /// An action of the window: `name` and its value as text.
    pub fn act(&mut self, name: &str, value: &str) -> Vec<Effect> {
        // A change after an error: the error was about what came before.
        if name != "next" {
            self.error = None;
        }
        let on = value == "true";
        let index = value.parse::<usize>().ok();
        match name {
            "next" => return self.next(),
            "back" => {
                if !matches!(self.page, Page::Installing | Page::Done) {
                    if let Some(pos) = PAGES.iter().position(|p| *p == self.page).and_then(|p| p.checked_sub(1)) {
                        self.error = None;
                        self.page = PAGES[pos];
                    }
                }
            }
            "close" => {
                if self.page != Page::Installing {
                    self.forget_secrets();
                    return vec![Effect::ClearSecrets, Effect::Quit];
                }
            }
            "reboot" => return vec![Effect::Reboot],
            "lang" => {
                if let Some(i) = index {
                    self.lang = i.min(LANGS.len() - 1);
                    let code = LANGS[self.lang].0;
                    i18n::set_lang(code);
                    if !self.keyboard_touched {
                        self.keyboard = default_keyboard(code);
                    }
                    if !self.zone_touched {
                        self.zone = self.machine.zones.iter().position(|z| z == default_timezone(code)).unwrap_or(self.zone);
                    }
                }
            }
            "edition" => {
                if matches!(value, "dxai" | "skl") {
                    self.edition = value.to_string();
                }
            }
            "keyboard" => {
                if let Some(i) = index {
                    self.keyboard = i.min(KEYBOARDS.len() - 1);
                    self.keyboard_touched = true;
                }
            }
            "zoneQuery" => self.zone_query = value.to_string(),
            "zone" => {
                if let Some(i) = index.filter(|i| *i < self.machine.zones.len()) {
                    self.zone = i;
                    self.zone_touched = true;
                }
            }
            "fullname" => {
                if !self.user_touched {
                    self.user = suggest_username(value);
                }
                self.fullname = value.to_string();
            }
            "user" => {
                // The field shows what the suggestion wrote: only a change by
                // hand stops the suggestion.
                if value.trim() != self.user {
                    self.user = value.trim().to_string();
                    self.user_touched = true;
                }
            }
            "pass1" => self.pass1 = value.to_string(),
            "pass2" => self.pass2 = value.to_string(),
            "studentUser" => self.student_user = value.trim().to_string(),
            "sklHomepage" => self.skl_homepage = value.trim().to_string(),
            "encrypt" => self.encrypt = on,
            "luks1" => self.luks1 = value.to_string(),
            "luks2" => self.luks2 = value.to_string(),
            "tpm" => {
                self.tpm = match value {
                    "auto" => TpmMode::Auto,
                    "off" => TpmMode::Off,
                    _ => TpmMode::Pin,
                }
            }
            "pin1" => self.pin1 = value.to_string(),
            "pin2" => self.pin2 = value.to_string(),
            "disk" => {
                if let Some(i) = index {
                    return self.select_disk(i);
                }
            }
            "oldLuks" => self.old_luks = value.to_string(),
            "unlock" => {
                if let Some(disk) = self.selected_disk().cloned() {
                    let file = sys::work_dir().join("existing-luks.key");
                    if sys::write_secret(&file, &self.old_luks) {
                        self.detecting = true;
                        self.unlock_error = false;
                        return vec![Effect::Detect { path: disk.path, keyfile: Some(file.to_string_lossy().into_owned()) }];
                    }
                }
            }
            "keep" => self.keep = on,
            "extraDisks" => {
                self.extra_disks_mount = if value == "mnt" { ExtraDisksMount::Mnt } else { ExtraDisksMount::RunMedia };
            }
            _ => {}
        }
        Vec::new()
    }

    /// The problem that keeps the page from going on, if any.
    fn problem(&mut self) -> Option<String> {
        match self.page {
            Page::Welcome if !self.machine.uefi => Some(tr("Tamagi needs a computer started in UEFI mode. Check the firmware (BIOS) options.")),
            Page::Welcome if self.machine.secure_boot => Some(tr("Turn Secure Boot off in the firmware (BIOS/UEFI) settings before installing Tamagi.")),
            Page::Region => {
                if self.user.is_empty() {
                    self.user = suggest_username(&self.fullname);
                }
                if let Err(key) = check_username(&self.user, sys::user_taken) {
                    Some(tr(key))
                } else if self.pass1.is_empty() {
                    Some(tr("The password cannot be empty."))
                } else if self.pass1 != self.pass2 {
                    Some(tr("The two passwords are not the same."))
                } else if self.is_skl() && check_username(&self.student_user, sys::user_taken).is_err() {
                    Some(tr("The username must start with a lowercase letter and contain only lowercase letters, digits, hyphen or underscore."))
                } else if self.is_skl() && self.student_user == self.user {
                    Some(tr("The student account must have a different username from the administrator."))
                } else if self.is_skl() && !(self.skl_homepage.starts_with("https://") || self.skl_homepage.starts_with("http://")) {
                    Some(tr("The school homepage URL must start with https:// or http://."))
                } else {
                    None
                }
            }
            Page::Disk => match self.selected_disk() {
                None => Some(tr("Choose a disk.")),
                Some(d) if !d.big_enough() => Some(tr("This disk is too small: Tamagi needs at least 24 GB.")),
                Some(_) if self.detecting => Some(tr("Looking at the disk… one moment.")),
                Some(_) if self.new_encryption() && self.luks1.chars().count() < MIN_DISK_PASSWORD => Some(tr("The disk password needs at least 8 characters.")),
                Some(_) if self.new_encryption() && self.luks1 != self.luks2 => Some(tr("The two passwords are not the same.")),
                Some(_) if self.tpm_mode() == TpmMode::Pin && self.pin1.chars().count() < MIN_TPM_PIN => Some(tr("The PIN needs at least 6 characters.")),
                Some(_) if self.tpm_mode() == TpmMode::Pin && self.pin1 != self.pin2 => Some(tr("The two PINs are not the same.")),
                Some(_) => None,
            },
            _ => None,
        }
    }

    /// Checks the page and goes on, or says what is missing.
    fn next(&mut self) -> Vec<Effect> {
        self.error = None;
        match self.page {
            Page::Review => return self.start(),
            Page::Installing => return Vec::new(),
            Page::Done => return if self.result == Some(0) { vec![Effect::Reboot] } else { vec![Effect::Quit] },
            Page::Region => sys::apply_keyboard(&KEYBOARDS[self.keyboard]),
            _ => {}
        }
        if let Some(problem) = self.problem() {
            self.error = Some(problem);
            return Vec::new();
        }
        if let Some(pos) = PAGES.iter().position(|p| *p == self.page).filter(|p| p + 1 < PAGES.len()) {
            self.page = PAGES[pos + 1];
        }
        Vec::new()
    }

    /// Writes the answers (and the secret files) and starts the installation.
    fn start(&mut self) -> Vec<Effect> {
        let Some(disk) = self.selected_disk().cloned() else { return Vec::new() };
        let dir = sys::work_dir();
        let Some(hash) = sys::hash_password(&self.pass1) else {
            self.error = Some(tr("Could not prepare the password (openssl)."));
            return Vec::new();
        };
        let mut answers = Answers {
            edition: self.edition.clone(),
            lang: self.lang_code().to_string(),
            keyboard: self.keyboard,
            timezone: self.machine.zones.get(self.zone).cloned().unwrap_or_else(|| "UTC".into()),
            user: self.user.clone(),
            fullname: self.fullname.clone(),
            password_hash: hash,
            student_user: self.is_skl().then(|| self.student_user.clone()),
            skl_homepage: self.is_skl().then(|| self.skl_homepage.clone()),
            tpm: self.tpm_mode(),
            keep: self.keeping().cloned(),
            extra_disks_mount: if self.other_disks().is_empty() { ExtraDisksMount::RunMedia } else { self.extra_disks_mount },
            verify_state: dir.join("verify").to_string_lossy().into_owned(),
            ..Answers::default()
        };
        if self.new_encryption() {
            let file = dir.join("luks.key");
            if !sys::write_secret(&file, &self.luks1) {
                self.error = Some(tr("Could not prepare the disk password."));
                return Vec::new();
            }
            answers.luks_keyfile = Some(file.to_string_lossy().into_owned());
        }
        // The password of the encrypted partition kept, only when it is kept.
        let existing = dir.join("existing-luks.key");
        if self.keeping_luks() && existing.is_file() {
            answers.existing_keyfile = Some(existing.to_string_lossy().into_owned());
        } else {
            let _ = std::fs::remove_file(&existing);
        }
        if self.tpm_mode() == TpmMode::Pin {
            let file = dir.join("tpm.pin");
            if !sys::write_secret(&file, &self.pin1) {
                self.error = Some(tr("Could not prepare the disk password."));
                return Vec::new();
            }
            answers.tpm_pinfile = Some(file.to_string_lossy().into_owned());
        }
        let answers_path = dir.join("answers");
        if !sys::write_secret(&answers_path, &answers.to_text()) {
            self.error = Some(tr("Could not write the answers of the installation."));
            return Vec::new();
        }
        self.page = Page::Installing;
        self.progress = 0;
        self.stage = tr("Preparing…");
        self.log.clear();
        vec![Effect::Install {
            disk: disk.path,
            answers: answers_path.to_string_lossy().into_owned(),
            log: dir.join("install.log").to_string_lossy().into_owned(),
        }]
    }

    // ── What the window draws ──────────────────────────────────────────────

    fn disk_name(disk: &Disk) -> String {
        if disk.model.is_empty() {
            disk.path.clone()
        } else {
            disk.model.clone()
        }
    }

    fn disks_json(&self) -> Json {
        let items: Vec<Json> = self
            .machine
            .disks
            .iter()
            .map(|disk| {
                let mut detail = vec![disk.path.clone()];
                if !disk.transport.is_empty() {
                    detail.push(disk.transport.to_uppercase());
                }
                if disk.removable {
                    detail.push(tr("removable"));
                }
                if !disk.big_enough() {
                    detail.push(tr("too small"));
                }
                Json::obj().with("name", Self::disk_name(disk)).with("detail", detail.join(" · ")).with("size", format_bytes(disk.bytes)).with("fits", disk.big_enough())
            })
            .collect();
        Json::Arr(items)
    }

    fn zones_json(&self) -> Json {
        let zones = &self.machine.zones;
        let items: Vec<Json> = filter_zones(zones, &self.zone_query)
            .into_iter()
            .take(ZONES_SHOWN)
            .map(|zone| {
                let index = zones.iter().position(|z| z == zone).unwrap_or(0);
                let (region, city) = zone.rsplit_once('/').unwrap_or(("", zone.as_str()));
                Json::obj().with("index", index).with("city", city.replace('_', " ")).with("region", region.replace('_', " ").replace('/', " · "))
            })
            .collect();
        Json::Arr(items)
    }

    /// The disk (and keeping the files) part of the disk page.
    fn found_json(&self) -> Json {
        let selected_name = self.selected_disk().map(|d| if d.model.is_empty() { d.path.clone() } else { format!("{} · {}", d.model, d.path) }).unwrap_or_default();
        let mut found = Json::obj().with("selectedName", selected_name.clone());
        if let Some(f) = &self.found {
            found = found.with("locked", f.locked()).with("preservable", f.preservable()).with("users", f.users()).with("keepDetail", format!("{} · {}: {}", selected_name, tr("Users found"), f.users()));
        }
        found
    }

    fn other_disks_json(&self) -> Json {
        let names: Vec<String> = self
            .other_disks()
            .iter()
            .map(|d| {
                let label = if d.model.is_empty() { d.path.clone() } else { format!("{} ({})", d.model, d.path) };
                format!("{label} · {}", format_bytes(d.bytes))
            })
            .collect();
        Json::from(names)
    }

    fn review_json(&self) -> Json {
        let disk_name = self.selected_disk().map(|d| format!("{} · {} · {}", Self::disk_name(d), d.path, format_bytes(d.bytes))).unwrap_or_default();
        let yes_no = |on: bool| if on { tr("yes") } else { tr("no") };
        let mut rows: Vec<(String, String)> = vec![
            (tr("Edition"), self.edition_name().to_string()),
            (tr("Disk"), disk_name),
            (tr("Language"), LANGS[self.lang].1.to_string()),
            (tr("Keyboard"), KEYBOARDS[self.keyboard].name.to_string()),
            (tr("Time zone"), self.machine.zones.get(self.zone).cloned().unwrap_or_default().replace('_', " ")),
            (tr("Your account"), if self.fullname.is_empty() { self.user.clone() } else { format!("{} ({})", setup::clean_fullname(&self.fullname), self.user) }),
            (tr("Encryption"), yes_no(self.encrypted())),
        ];
        if !self.other_disks().is_empty() {
            let extra = match self.extra_disks_mount {
                ExtraDisksMount::RunMedia => tr("/run/media (on demand)"),
                ExtraDisksMount::Mnt => tr("/mnt/… (mounted automatically, files kept)"),
            };
            rows.push((tr("Other disks"), extra));
        }
        if self.is_skl() {
            rows.push((tr("Student account"), format!("{} (auto-login)", self.student_user)));
            rows.push((tr("School homepage"), self.skl_homepage.clone()));
        }
        if self.encrypted() {
            let unlock = match self.tpm_mode() {
                TpmMode::Pin => tr("TPM chip + PIN"),
                TpmMode::Auto => tr("TPM chip, automatic"),
                TpmMode::Off => tr("Disk password only"),
            };
            rows.push((tr("Unlock at startup"), unlock));
        }
        let warning = match self.keeping() {
            Some(found) => format!("{} ({}: {})", tr("The system on this disk is replaced and your home folder is kept"), tr("Users found"), found.users()),
            None => tr("Everything on this disk will be erased. Once it starts there is no way to undo it."),
        };
        let rows: Vec<Json> = rows.into_iter().map(|(label, value)| Json::obj().with("label", label).with("value", value)).collect();
        Json::obj().with("rows", Json::Arr(rows)).with("warning", warning).with("keeping", self.keeping().is_some())
    }

    /// Everything the window shows, as JSON (passwords never go in it).
    pub fn state_json(&self) -> String {
        let step = (PAGES.iter().position(|p| *p == self.page).unwrap_or(0) + 1).min(STEPS);
        let tpm = match self.tpm {
            TpmMode::Pin => "pin",
            TpmMode::Auto => "auto",
            TpmMode::Off => "off",
        };
        let langs: Vec<&str> = LANGS.iter().map(|(_, name, _)| *name).collect();
        let keyboards: Vec<&str> = KEYBOARDS.iter().map(|kb| kb.name).collect();
        let tail: Vec<String> = self.log.iter().rev().take(40).rev().cloned().collect();
        Json::obj()
            .with("page", self.page.id())
            .with("step", step)
            .with("steps", STEPS)
            .with("stepLabel", tr(self.page.label()))
            .with("title", self.title())
            .with("lang", self.lang)
            .with("langs", langs)
            .with("edition", self.edition.as_str())
            .with("skl", self.is_skl())
            .with("secureBoot", self.machine.secure_boot)
            .with("keyboard", self.keyboard)
            .with("keyboards", keyboards)
            .with("zone", self.zone)
            .with("zoneChosen", self.machine.zones.get(self.zone).cloned().unwrap_or_default().replace('_', " "))
            .with("zoneQuery", self.zone_query.as_str())
            .with("zones", self.zones_json())
            .with("fullname", self.fullname.as_str())
            .with("user", self.user.as_str())
            .with("studentUser", self.student_user.as_str())
            .with("sklHomepage", self.skl_homepage.as_str())
            .with("disks", self.disks_json())
            .with("disk", self.disk.map(Json::from).unwrap_or(Json::Num(-1.0)))
            .with("detecting", self.detecting)
            .with("found", self.found_json())
            .with("unlockError", self.unlock_error)
            .with("keep", self.keep)
            .with("otherDisks", self.other_disks_json())
            .with("extraDisks", if self.extra_disks_mount == ExtraDisksMount::Mnt { "mnt" } else { "media" })
            .with("encrypt", self.encrypt)
            .with("keepingLuks", self.keeping_luks())
            .with("keepingPlain", self.keeping_plain())
            .with("encrypted", self.encrypted())
            .with("tpmPresent", self.machine.tpm_present)
            .with("tpm", tpm)
            .with("review", self.review_json())
            .with("error", self.error.clone())
            .with("progress", self.progress)
            .with("stage", self.stage.as_str())
            .with("log", self.log.join("\n"))
            .with("logTail", tail.join("\n"))
            .with("logPath", sys::work_dir().join("install.log").to_string_lossy().into_owned())
            .with("result", self.result)
            .to_text()
    }
}

/// Secrets left by a window that was killed: never reused.
pub fn remove_secret_files() {
    let dir = sys::work_dir();
    for name in SECRET_FILES {
        let _ = std::fs::remove_file(dir.join(name));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn disk(path: &str, gb: u64) -> Disk {
        Disk { path: path.into(), bytes: gb * 1024 * 1024 * 1024, model: format!("Disk {path}"), transport: "nvme".into(), removable: false }
    }

    fn machine(disks: Vec<Disk>) -> Machine {
        Machine {
            edition: "dxai".into(),
            default_lang: "en".into(),
            zones: vec!["UTC".into(), "America/Sao_Paulo".into(), "Europe/Paris".into()],
            disks,
            tpm_present: true,
            uefi: true,
            secure_boot: false,
        }
    }

    #[test]
    fn a_single_disk_that_fits_is_chosen_and_looked_at() {
        let (app, effects) = Installer::new(machine(vec![disk("/dev/sda", 8), disk("/dev/nvme0n1", 256)]));
        assert_eq!(app.disk, Some(1));
        assert_eq!(effects, vec![Effect::Detect { path: "/dev/nvme0n1".into(), keyfile: None }]);
        let (app, effects) = Installer::new(machine(vec![disk("/dev/sda", 64), disk("/dev/nvme0n1", 256)]));
        assert_eq!(app.disk, None);
        assert!(effects.is_empty());
    }

    #[test]
    fn secure_boot_keeps_the_first_page() {
        let mut m = machine(vec![]);
        m.secure_boot = true;
        let (mut app, _) = Installer::new(m);
        app.act("next", "");
        assert_eq!(app.page, Page::Welcome);
        assert!(app.error.is_some());
    }

    #[test]
    fn the_account_is_checked_before_the_disk() {
        let (mut app, _) = Installer::new(machine(vec![disk("/dev/nvme0n1", 256)]));
        app.act("next", "");
        assert_eq!(app.page, Page::Region);
        app.act("next", "");
        assert_eq!(app.page, Page::Region, "an empty account stays");
        app.act("fullname", "Ana Lima");
        assert_eq!(app.user, "ana");
        app.act("user", "ana"); // what the field echoes back is not a change by hand
        assert!(!app.user_touched);
        app.act("pass1", "secret1");
        app.act("pass2", "secret2");
        app.act("next", "");
        assert_eq!(app.page, Page::Region);
        app.act("pass2", "secret1");
        app.act("next", "");
        assert_eq!(app.page, Page::Disk);
        assert!(app.error.is_none());
    }

    #[test]
    fn encryption_needs_matching_passwords_and_pin() {
        let (mut app, _) = Installer::new(machine(vec![disk("/dev/nvme0n1", 256)]));
        app.page = Page::Disk;
        app.detected("/dev/nvme0n1", Found::default(), 0);
        app.act("encrypt", "true");
        app.act("luks1", "short");
        app.act("next", "");
        assert_eq!(app.page, Page::Disk);
        app.act("luks1", "longpassword");
        app.act("luks2", "longpassword");
        app.act("next", "");
        assert_eq!(app.page, Page::Disk, "the PIN is still missing");
        app.act("pin1", "246810");
        app.act("pin2", "246810");
        app.act("next", "");
        assert_eq!(app.page, Page::Review);
        app.act("tpm", "off");
        assert_eq!(app.tpm_mode(), TpmMode::Off);
    }

    #[test]
    fn a_kept_home_folder_suggests_its_user() {
        let (mut app, _) = Installer::new(machine(vec![disk("/dev/vda", 64)]));
        app.act("disk", "0");
        assert!(app.detecting);
        app.detected("/dev/vda", Found::parse("PRESERVABLE=btrfs-subvol\nUSERS=ana bia\n"), 0);
        assert!(!app.detecting);
        assert!(app.keep);
        assert_eq!(app.user, "ana");
        // A result for another disk is ignored.
        app.detected("/dev/sdb", Found::default(), 0);
        assert!(app.found.is_some());
    }

    #[test]
    fn the_state_never_holds_a_password() {
        let (mut app, _) = Installer::new(machine(vec![disk("/dev/nvme0n1", 256)]));
        for (field, value) in [("pass1", "hunter2pass"), ("pass2", "hunter2pass"), ("luks1", "diskdiskpw"), ("pin1", "135799"), ("oldLuks", "oldoldpw")] {
            app.act(field, value);
        }
        let state = app.state_json();
        for secret in ["hunter2pass", "diskdiskpw", "135799", "oldoldpw"] {
            assert!(!state.contains(secret), "{secret} leaked into the state");
        }
        assert!(state.contains(r#""page":"welcome""#));
    }

    #[test]
    fn the_language_follows_into_keyboard_and_zone() {
        let (mut app, _) = Installer::new(machine(vec![]));
        let pt = LANGS.iter().position(|(code, _, _)| *code == "pt").unwrap();
        app.act("lang", &pt.to_string());
        assert_eq!(app.machine.zones[app.zone], "America/Sao_Paulo");
        assert_eq!(app.keyboard, default_keyboard("pt"));
        i18n::set_lang("en");
    }
}
