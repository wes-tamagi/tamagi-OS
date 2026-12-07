//! The first-login choices as a state machine with no toolkit in it:
//! Welcome → Apps → GPU & drivers → Browser → (Encrypted disk) → Review →
//! Installing → Done. The window (`qml/Welcome.qml`, through
//! `firstrun_qobject`) sends actions and draws `state_json`.
//!
//! Like the first boot of openSUSE Aeon, expanded for workstations and gaming:
//! a curated list of basics, hardware-aware GPU & compute drivers, and a
//! browser choice. Everything else in the catalog stays one command away in
//! `tamagi pkg`.

use crate::catalog::{self, format_size, pretty_size, short_name, tagline, Item};
use crate::flow::{self, Page};
use crate::i18n::{capitalized, tr};
use crate::json::Json;
use crate::method::{classify, Method};
use crate::plan::{self, browser_action, methods_for, Choices, Step, BROWSERS};
use crate::progress::{parse_line, Line, Tracker};
use crate::review::{self, Row};
use crate::system::Event;
use std::collections::BTreeSet;

/// Lines of output kept for the details panel.
const LOG_LINES: usize = 400;

/// What the window has to do after an action.
#[derive(Debug, Clone, PartialEq)]
pub enum Effect {
    /// Run the plan (in the background); the notification at the end.
    Install { steps: Vec<Step>, notification: (String, String) },
    Quit,
}

/// What the first-login window offers on this computer.
pub struct Offer {
    pub catalog: Vec<Item>,
    /// The basics: (index in `catalog`, ticked by default).
    pub basics: Vec<(usize, bool)>,
    /// The GPU & hardware drivers: (index in `catalog`, ticked by default).
    pub drivers: Vec<(usize, bool)>,
    /// Detected GPU vendor names (e.g., "NVIDIA", "AMD Radeon", "Intel").
    pub gpus: Vec<String>,
    pub disk_question: bool,
}

impl Offer {
    pub fn detect() -> Self {
        let catalog = catalog::load();
        let basics = catalog::load_basics(&catalog);
        let drivers = catalog::load_drivers(&catalog);
        Offer { basics, drivers, gpus: crate::system::detect_gpus(), disk_question: crate::system::tpm_question_applies(), catalog }
    }
}

pub struct FirstRun {
    page: Page,
    catalog: Vec<Item>,
    /// The basics offered, as indices in `catalog`, in the order shown.
    basics: Vec<usize>,
    /// The GPU & hardware drivers offered, as indices in `catalog`.
    drivers: Vec<usize>,
    gpus: Vec<String>,
    filter: String,
    /// Index in `plan::BROWSERS`; `BROWSERS.len()` is "not now".
    browser: usize,
    browser_method: usize,
    checked: BTreeSet<usize>,
    disk_question: bool,
    tpm: bool,
    // Installing
    steps: Vec<Step>,
    tracker: Tracker,
    /// The command of the plan running now; `steps.len()` once all ended.
    running: Option<usize>,
    stage: String,
    log: Vec<String>,
    /// "Could not install: …" lines printed by the installers.
    failures: Vec<String>,
    /// A command of the plan ended with an error.
    failed: bool,
    installed: bool,
}

fn approx(mb: f64) -> String {
    format!("≈ {}", format_size(mb))
}

impl FirstRun {
    pub fn new(offer: Offer) -> Self {
        let mut checked: BTreeSet<usize> = offer.basics.iter().filter(|(_, on)| *on).map(|(index, _)| *index).collect();
        checked.extend(offer.drivers.iter().filter(|(_, on)| *on).map(|(index, _)| *index));
        FirstRun {
            page: Page::Welcome,
            catalog: offer.catalog,
            basics: offer.basics.iter().map(|(index, _)| *index).collect(),
            drivers: offer.drivers.iter().map(|(index, _)| *index).collect(),
            gpus: offer.gpus,
            filter: String::new(),
            browser: BROWSERS.len(),
            browser_method: 0,
            checked,
            disk_question: offer.disk_question,
            tpm: false,
            steps: Vec::new(),
            tracker: Tracker::new(&[]),
            running: None,
            stage: String::new(),
            log: Vec::new(),
            failures: Vec::new(),
            failed: false,
            installed: false,
        }
    }

    fn pages(&self) -> Vec<Page> {
        flow::pages(self.disk_question)
    }

    /// The ways the browser chosen can be installed.
    fn methods(&self) -> &'static [(&'static str, &'static str)] {
        BROWSERS.get(self.browser).map(|(id, _)| methods_for(id)).unwrap_or(&[])
    }

    /// The flag of the install method chosen for the browser.
    fn method_flag(&self) -> &'static str {
        self.methods().get(self.browser_method).map(|(flag, _)| *flag).unwrap_or("flatpak")
    }

    /// Every catalog index offered across Apps and Drivers, in display order without duplicates.
    fn offered_indices(&self) -> Vec<usize> {
        let mut out = Vec::with_capacity(self.basics.len() + self.drivers.len());
        for &idx in self.basics.iter().chain(self.drivers.iter()) {
            if !out.contains(&idx) {
                out.push(idx);
            }
        }
        out
    }

    fn picked(&self) -> Vec<&Item> {
        self.offered_indices().into_iter().filter(|index| self.checked.contains(index)).filter_map(|index| self.catalog.get(index)).collect()
    }

    pub fn choices(&self) -> Choices {
        Choices {
            browser: BROWSERS.get(self.browser).map(|(id, _)| (id.to_string(), self.method_flag().to_string())),
            picked: self.picked().into_iter().map(|item| item.action.clone()).collect(),
            tpm: self.disk_question && self.tpm,
        }
    }

    /// Everything that will be installed, for the review page.
    fn review_rows(&self) -> Vec<Row> {
        let mut rows = Vec::new();
        if let Some((id, name)) = BROWSERS.get(self.browser) {
            let action = browser_action(id, self.method_flag());
            let size_mb = self.catalog.iter().find(|item| item.id == *id).and_then(Item::size_mb);
            rows.push(Row { name: name.to_string(), method: classify(&action), size_mb });
        }
        for item in self.picked() {
            rows.push(Row { name: short_name(&tr(&item.desc)), method: item.method(), size_mb: item.size_mb() });
        }
        review::dedup(rows)
    }

    /// An action of the window: `name` and its value as text.
    pub fn act(&mut self, name: &str, value: &str) -> Vec<Effect> {
        let index = value.parse::<usize>().ok();
        match name {
            "next" => match self.page {
                Page::Review => return self.install(),
                Page::Installing => {}
                Page::Done => return vec![Effect::Quit],
                page => {
                    if let Some(next) = flow::next(&self.pages(), page) {
                        self.page = next;
                    }
                }
            },
            "back" => {
                if let Some(page) = flow::back(&self.pages(), self.page) {
                    self.page = page;
                }
            }
            "skip" => {
                if self.page == Page::Welcome {
                    self.checked.clear();
                    self.browser = BROWSERS.len();
                    self.tpm = false;
                    return self.install();
                }
            }
            "close" => return vec![Effect::Quit],
            "filter" => self.filter = value.to_string(),
            "browser" => {
                if let Some(i) = index {
                    self.browser = i.min(BROWSERS.len());
                    // A browser with fewer ways to install keeps a valid one.
                    self.browser_method = self.browser_method.min(self.methods().len().saturating_sub(1));
                }
            }
            "browserMethod" => {
                if let Some(i) = index {
                    self.browser_method = i.min(self.methods().len().saturating_sub(1));
                }
            }
            "toggle" => {
                if let Some(i) = index.filter(|i| self.offered_indices().contains(i)) {
                    if !self.checked.remove(&i) {
                        self.checked.insert(i);
                    }
                }
            }
            "tpm" => self.tpm = value == "true",
            _ => {}
        }
        Vec::new()
    }

    /// Starts the installation (or just finishes, when nothing was chosen).
    fn install(&mut self) -> Vec<Effect> {
        let steps = plan::steps(&self.choices());
        self.tracker = Tracker::new(&steps);
        self.running = None;
        self.steps = steps.clone();
        self.installed = !steps.is_empty();
        self.stage.clear();
        self.log.clear();
        self.failures.clear();
        self.failed = false;
        // Nothing to install: straight to the end (the stamp is still written).
        self.page = if steps.is_empty() { Page::Done } else { Page::Installing };
        let notification = (tr("Your apps are ready"), tr("What you chose at first login has been installed."));
        vec![Effect::Install { steps, notification }]
    }

    pub fn event(&mut self, event: Event) {
        match event {
            Event::Started(index) => {
                self.tracker.start(index);
                self.running = Some(index);
                self.stage.clear();
                if let Some(step) = self.steps.get(index) {
                    let line = format!("$ {}", step.argv.join(" "));
                    self.push_log(line);
                }
            }
            Event::Output(raw) => {
                let line = parse_line(&raw);
                if let Some(stage) = self.tracker.line(&line) {
                    self.stage = stage;
                }
                let text = match line {
                    Line::Stage { n, total, title } => format!("── [{n}/{total}] {title}"),
                    Line::Heading(title) => format!("── {title}"),
                    Line::Text(text) => text,
                    Line::Blank => return,
                };
                let shown = text.trim_start();
                if [tr("Could not install"), tr("Finished with failures in")].iter().any(|prefix| shown.starts_with(prefix.as_str())) {
                    self.failures.push(shown.to_string());
                }
                self.push_log(text);
            }
            Event::Ended(index, ok) => {
                let _ = index;
                if !ok {
                    self.failed = true;
                }
            }
            Event::Finished => {
                self.tracker.finish();
                self.running = Some(self.steps.len());
                self.page = Page::Done;
            }
        }
    }

    fn push_log(&mut self, line: String) {
        if self.log.len() >= LOG_LINES {
            let extra = self.log.len() + 1 - LOG_LINES;
            self.log.drain(..extra);
        }
        self.log.push(line);
    }

    // ── What the window draws ──────────────────────────────────────────────

    fn page_id(page: Page) -> &'static str {
        match page {
            Page::Welcome => "welcome",
            Page::Apps => "apps",
            Page::Drivers => "drivers",
            Page::Browser => "browser",
            Page::Disk => "disk",
            Page::Review => "review",
            Page::Installing => "installing",
            Page::Done => "done",
        }
    }

    fn method_json(method: Method) -> Json {
        let kind = match method {
            Method::Flatpak => "flatpak",
            Method::Native => "native",
            Method::User => "user",
            Method::Box => "box",
            Method::Container => "container",
            Method::Command => "command",
        };
        Json::obj().with("kind", kind).with("label", tr(method.label())).with("short", tr(method.short())).with("explanation", tr(method.explanation())).with("lock", method.asks_password())
    }

    /// A catalog list grouped by category, narrowed by `query`.
    fn sections_json(&self, indices: &[usize], query: &str) -> (Json, usize) {
        let needle = query.trim().to_lowercase();
        let mut sections = Vec::new();
        let mut matched = 0usize;
        for category in catalog::categories(&self.catalog, indices) {
            let cat_tr = tr(category);
            let mut items = Vec::new();
            for &index in indices {
                let Some(item) = self.catalog.get(index).filter(|item| item.category == category) else { continue };
                let desc = tr(&item.desc);
                if !needle.is_empty() && !desc.to_lowercase().contains(&needle) && !item.id.to_lowercase().contains(&needle) && !cat_tr.to_lowercase().contains(&needle) {
                    continue;
                }
                matched += 1;
                items.push(
                    Json::obj()
                        .with("index", index)
                        .with("id", item.id.as_str())
                        .with("name", short_name(&desc))
                        .with("tagline", tagline(&desc).map(|t| capitalized(&t)))
                        .with("method", Self::method_json(item.method()))
                        .with("size", pretty_size(&item.size))
                        .with("checked", self.checked.contains(&index)),
                );
            }
            if !items.is_empty() {
                sections.push(Json::obj().with("title", cat_tr).with("items", Json::Arr(items)));
            }
        }
        (Json::Arr(sections), matched)
    }

    fn summary(&self) -> String {
        let picked = self.picked();
        let total: f64 = picked.iter().filter_map(|i| i.size_mb()).sum();
        if picked.is_empty() {
            tr("Nothing selected")
        } else {
            format!("{} {} · {}", picked.len(), tr("selected"), approx(total))
        }
    }

    fn gpu_notice(&self) -> String {
        if self.gpus.is_empty() {
            tr("Graphics hardware: standard Mesa & Vulkan drivers are active. Tick extra GPU compute or codec layers below only if your workload needs them.")
        } else if self.gpus.iter().any(|g| g.contains("NVIDIA")) {
            format!("{}: {} — {}", tr("Detected hardware"), self.gpus.join(", "), tr("tick NVIDIA GeForce / RTX drivers below for full Wayland, Vulkan, and NVENC acceleration."))
        } else {
            format!("{}: {} — {}", tr("Detected hardware"), self.gpus.join(", "), tr("open-source Mesa & 32/64-bit Vulkan are already active; compute stacks (ROCm / oneAPI) and extra codecs below are optional."))
        }
    }

    fn browsers_json(&self) -> Json {
        let mut items: Vec<Json> = BROWSERS
            .iter()
            .map(|(id, name)| {
                let size = self.catalog.iter().find(|item| item.id == *id).map(|item| format!("≈ {}", pretty_size(&item.size)));
                Json::obj().with("name", *name).with("size", size)
            })
            .collect();
        items.push(Json::obj().with("name", capitalized(&tr("not now"))).with("size", Json::Null));
        Json::Arr(items)
    }

    fn browser_methods_json(&self) -> Json {
        let items: Vec<Json> = self
            .methods()
            .iter()
            .map(|(flag, key)| {
                let explained = tr(key);
                Json::obj().with("method", Self::method_json(classify(&browser_action("x", flag)))).with("text", capitalized(&tagline(&explained).unwrap_or(explained)))
            })
            .collect();
        Json::Arr(items)
    }

    fn review_json(&self) -> Json {
        let rows = self.review_rows();
        let tpm = self.disk_question && self.tpm;
        let groups: Vec<Json> = review::grouped(&rows)
            .into_iter()
            .map(|(method, group)| {
                let items: Vec<Json> = group.iter().map(|row| Json::obj().with("name", row.name.as_str()).with("size", row.size_mb.map(format_size).unwrap_or_default())).collect();
                Json::obj().with("method", Self::method_json(method)).with("items", Json::Arr(items))
            })
            .collect();
        let mut names = review::password_names(&rows);
        if tpm {
            names.push(tr("Encrypted disk"));
        }
        Json::obj()
            .with("empty", rows.is_empty() && !tpm)
            .with("groups", Json::Arr(groups))
            .with("tpm", tpm)
            .with("total", approx(review::total_mb(&rows)))
            .with("password", if names.is_empty() { Json::Null } else { Json::from(format!("{}: {}", tr("Asks for the password"), names.join(", "))) })
            .with("finishLabel", if self.choices().is_empty() { tr("Finish") } else { tr("Install") })
    }

    fn steps_json(&self) -> Json {
        let items: Vec<Json> = self
            .steps
            .iter()
            .enumerate()
            .map(|(index, step)| {
                let state = match self.running {
                    Some(current) if current == index => "running",
                    Some(current) if current > index => "done",
                    _ => "waiting",
                };
                let stage = if self.running == Some(index) { self.stage.clone() } else { String::new() };
                Json::obj().with("title", tr(step.title)).with("state", state).with("stage", stage)
            })
            .collect();
        Json::Arr(items)
    }

    pub fn state_json(&self) -> String {
        let pages = self.pages();
        let current = pages.iter().position(|p| *p == self.page).unwrap_or(0);
        let (apps, matched) = self.sections_json(&self.basics, &self.filter);
        let (drivers, _) = self.sections_json(&self.drivers, "");
        let legend: Vec<Json> = Method::LEGEND.iter().map(|m| Self::method_json(*m)).collect();
        let problems = self.failed || !self.failures.is_empty();
        Json::obj()
            .with("page", Self::page_id(self.page))
            .with("step", current + 1)
            .with("steps", pages.len())
            .with("stepLabel", tr(self.page.label()))
            .with("legend", Json::Arr(legend))
            .with("summary", self.summary())
            .with("filter", self.filter.as_str())
            .with("basicsOffered", !self.basics.is_empty())
            .with("apps", apps)
            .with("appsMatched", matched)
            .with("driversOffered", !self.drivers.is_empty())
            .with("drivers", drivers)
            .with("gpuNotice", self.gpu_notice())
            .with("browsers", self.browsers_json())
            .with("browser", self.browser)
            .with("browserNone", BROWSERS.len())
            .with("browserMethods", self.browser_methods_json())
            .with("browserMethod", self.browser_method)
            .with("tpm", self.tpm)
            .with("review", self.review_json())
            .with("progress", f64::from(self.tracker.fraction()))
            .with("installSteps", self.steps_json())
            .with("log", self.log.join("\n"))
            .with("installed", self.installed)
            .with("problems", problems)
            .with("failures", self.failures.clone())
            .to_text()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn offer() -> Offer {
        let catalog = catalog::parse_catalog(
            "# id\tcategory\tsize\taction\tdesc\n\
             kcalc\tUtilities\t5MB\tflatpak:org.kde.kcalc\tCalculator — simple sums\n\
             steam\tGames\t1GB\tflatpak:com.valvesoftware.Steam\tSteam — the game store\n\
             nvidia\tDrivers\t900MB\tnvidia\tNVIDIA driver — GeForce and RTX\n",
        );
        Offer { basics: vec![(0, true), (1, false)], drivers: vec![(2, false)], gpus: vec!["NVIDIA".into()], disk_question: false, catalog }
    }

    #[test]
    fn walks_the_pages_and_back() {
        let mut app = FirstRun::new(offer());
        for expected in [Page::Apps, Page::Drivers, Page::Browser, Page::Review] {
            app.act("next", "");
            assert_eq!(app.page, expected);
        }
        app.act("back", "");
        assert_eq!(app.page, Page::Browser);
    }

    #[test]
    fn toggles_only_what_is_offered() {
        let mut app = FirstRun::new(offer());
        assert_eq!(app.picked().len(), 1);
        app.act("toggle", "1");
        app.act("toggle", "0");
        assert_eq!(app.picked().iter().map(|i| i.id.as_str()).collect::<Vec<_>>(), ["steam"]);
        app.act("toggle", "99");
        assert_eq!(app.picked().len(), 1);
    }

    #[test]
    fn skip_installs_nothing_and_finishes() {
        let mut app = FirstRun::new(offer());
        let effects = app.act("skip", "");
        assert_eq!(app.page, Page::Done);
        assert!(matches!(&effects[..], [Effect::Install { steps, .. }] if steps.is_empty()));
    }

    #[test]
    fn a_browser_keeps_a_valid_method() {
        let mut app = FirstRun::new(offer());
        let chrome = BROWSERS.iter().position(|(id, _)| *id == "chrome").unwrap();
        app.act("browser", &chrome.to_string());
        let last = app.methods().len() - 1;
        app.act("browserMethod", &last.to_string());
        let opera = BROWSERS.iter().position(|(id, _)| *id == "opera-gx").unwrap();
        app.act("browser", &opera.to_string());
        assert!(app.browser_method < app.methods().len());
    }

    #[test]
    fn the_filter_narrows_the_apps() {
        let mut app = FirstRun::new(offer());
        app.act("filter", "steam");
        let state = app.state_json();
        assert!(state.contains(r#""appsMatched":1"#));
        assert!(state.contains(r#""page":"welcome""#));
    }

    #[test]
    fn installer_output_reaches_the_failures() {
        let mut app = FirstRun::new(offer());
        app.act("next", "");
        app.act("next", "");
        app.act("next", "");
        app.act("next", "");
        let effects = app.act("next", "");
        assert!(matches!(&effects[..], [Effect::Install { steps, .. }] if !steps.is_empty()));
        assert_eq!(app.page, Page::Installing);
        app.event(Event::Started(0));
        app.event(Event::Output("Could not install: Calculator".into()));
        app.event(Event::Ended(0, false));
        app.event(Event::Finished);
        assert_eq!(app.page, Page::Done);
        assert!(app.state_json().contains(r#""problems":true"#));
    }
}
