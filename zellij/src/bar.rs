//! The `bar` role: the tab bar of a session. It looks like Zellij's tab bar,
//! with two differences: where that one says "Zellij", this one says which
//! team the session belongs to, and at its right end two buttons open a
//! pane where a new terminal pane would open: `+` a shell, `🤖` an agent.

use crate::guest::team_label;
use crate::view::{color_code, styled_span, truncate, Style};
use crate::State;
use std::collections::BTreeMap;
use std::path::PathBuf;
use unicode_width::UnicodeWidthStr;
use zellij_tile::prelude::{
    get_focused_pane_info, get_pane_cwd, get_plugin_ids, open_terminal, run_command,
    set_selectable, switch_tab_to, Event, InputMode, ModeInfo, Mouse, PaletteColor, PaneId,
    TabInfo,
};

const ARROW: &str = "\u{e0b0}";

/// A button at the right end of the bar.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Button {
    /// A new pane with a shell.
    Shell,
    /// A new pane running `agent_command`.
    Agent,
}

/// The buttons, in the order they are drawn, and what each says.
pub const BUTTONS: [(Button, &str); 2] = [(Button::Shell, "+"), (Button::Agent, "\u{1f916}")];

/// The command the button runs when `agent_command` is not set.
pub const DEFAULT_AGENT_COMMAND: &str = "claude";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BarColors {
    pub label: PaletteColor,
    pub tab_text: PaletteColor,
    pub tab: PaletteColor,
    pub active_text: PaletteColor,
    pub active: PaletteColor,
}

impl BarColors {
    /// The colours Zellij's own tab bar gives its tabs; the label is in the
    /// colour of the active tab. The bar itself has no colour: it shows the
    /// terminal's background.
    pub fn from_mode_info(info: &ModeInfo) -> BarColors {
        let colors = &info.style.colors;
        BarColors {
            label: colors.ribbon_selected.background,
            tab_text: colors.ribbon_unselected.base,
            tab: colors.ribbon_unselected.background,
            active_text: colors.ribbon_selected.base,
            active: colors.ribbon_selected.background,
        }
    }
}

#[derive(Debug)]
pub struct BarState {
    pub tabs: Vec<TabInfo>,
    pub session: Option<String>,
    pub mode: InputMode,
    pub colors: BarColors,
    /// Whether the terminal draws the arrow glyph between tabs.
    pub arrows: bool,
    /// Where each tab was last drawn: first column, the column after its
    /// last, and the tab's position.
    pub regions: Vec<(usize, usize, usize)>,
    /// Where the buttons were last drawn: first column, the column after
    /// the last, and which button.
    pub buttons: Vec<(usize, usize, Button)>,
    /// The program and arguments the agent button runs (`agent_command`).
    pub agent_command: Vec<String>,
}

impl Default for BarState {
    fn default() -> Self {
        BarState {
            tabs: Vec::new(),
            session: None,
            mode: InputMode::default(),
            colors: BarColors::from_mode_info(&ModeInfo::default()),
            arrows: true,
            regions: Vec::new(),
            buttons: Vec::new(),
            agent_command: agent_command(None),
        }
    }
}

/// `zellij action new-pane` running the agent button's command in
/// `session`, in a pane that closes when the command exits.
pub fn agent_pane_argv(session: &str, cwd: Option<&str>, command: &[String]) -> Vec<String> {
    let mut argv: Vec<String> = ["zellij", "--session", session, "action", "new-pane"]
        .iter()
        .map(|s| s.to_string())
        .collect();
    argv.push("--close-on-exit".to_string());
    if let Some(cwd) = cwd {
        argv.extend(["--cwd".to_string(), cwd.to_string()]);
    }
    argv.push("--".to_string());
    argv.extend(command.iter().cloned());
    argv
}

/// The agent button's command from the `agent_command` setting: its words,
/// or `claude` when the setting is absent or blank.
pub fn agent_command(setting: Option<&str>) -> Vec<String> {
    let words: Vec<String> = setting
        .unwrap_or_default()
        .split_whitespace()
        .map(str::to_string)
        .collect();
    if words.is_empty() {
        vec![DEFAULT_AGENT_COMMAND.to_string()]
    } else {
        words
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Label,
    Tab,
    Active,
    Button,
}

/// One run of the bar: the label, a tab, or a "more tabs" marker (which is
/// drawn as a tab and leads to the first tab it stands for).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Piece {
    pub text: String,
    pub kind: Kind,
    pub tab: Option<usize>,
}

/// What a tab says: its name, and what Zellij's own bar adds to it.
pub fn tab_text(tab: &TabInfo, mode: InputMode) -> String {
    let mut text: String = tab.name.chars().filter(|c| !c.is_control()).collect();
    if tab.active && mode == InputMode::RenameTab && text.is_empty() {
        text = "Enter name...".to_string();
    }
    if tab.is_fullscreen_active {
        text.push_str(" (FULLSCREEN)");
    }
    if tab.is_sync_panes_active {
        text.push_str(" (SYNC)");
    }
    text
}

/// The columns a piece takes: its text, a space either side, and for a
/// tab the separator before and after it (one gap without arrow glyphs).
fn piece_width(text: &str, kind: Kind, arrows: bool) -> usize {
    let separators = match (kind, arrows) {
        (Kind::Label, _) => 0,
        (_, true) => 2,
        (_, false) => 1,
    };
    text.width() + 2 + separators
}

/// The columns the buttons take, each drawn as a tab is.
pub fn buttons_width(arrows: bool) -> usize {
    BUTTONS
        .iter()
        .map(|(_, text)| piece_width(text, Kind::Button, arrows))
        .sum()
}

/// The bar's pieces for `cols` columns: the label, then every tab, or, when
/// they do not all fit, the active tab with as many neighbours as fit and a
/// marker counting the tabs left out on each side. The columns of the
/// buttons at the right end are kept free. `tabs` are `(text, active)` in tab
/// order.
pub fn bar_pieces(label: &str, tabs: &[(String, bool)], cols: usize, arrows: bool) -> Vec<Piece> {
    let mut pieces = vec![Piece {
        text: label.to_string(),
        kind: Kind::Label,
        tab: None,
    }];
    let space = cols
        .saturating_sub(piece_width(label, Kind::Label, arrows))
        .saturating_sub(buttons_width(arrows));
    let width = |text: &str| piece_width(text, Kind::Tab, arrows);
    let before = |lo: usize| format!("\u{2190} +{lo}");
    let after = |hi: usize| format!("+{} \u{2192}", tabs.len() - 1 - hi);
    // The columns the tabs `lo..=hi` take with the markers they need.
    let span = |lo: usize, hi: usize| {
        let mut total: usize = tabs[lo..=hi].iter().map(|(text, _)| width(text)).sum();
        if lo > 0 {
            total += width(&before(lo));
        }
        if hi + 1 < tabs.len() {
            total += width(&after(hi));
        }
        total
    };
    if tabs.is_empty() {
        return pieces;
    }
    let active = tabs.iter().position(|(_, active)| *active).unwrap_or(0);
    let (mut lo, mut hi) = (0, tabs.len() - 1);
    if span(lo, hi) > space {
        (lo, hi) = (active, active);
        loop {
            let mut grew = false;
            if hi + 1 < tabs.len() && span(lo, hi + 1) <= space {
                hi += 1;
                grew = true;
            }
            if lo > 0 && span(lo - 1, hi) <= space {
                lo -= 1;
                grew = true;
            }
            if !grew {
                break;
            }
        }
    }
    let tab = |text: String, kind: Kind, position: usize| Piece {
        text,
        kind,
        tab: Some(position),
    };
    if lo > 0 {
        pieces.push(tab(before(lo), Kind::Tab, lo - 1));
    }
    for (position, (text, is_active)) in tabs.iter().enumerate().take(hi + 1).skip(lo) {
        let mut text = text.clone();
        if lo == hi {
            // Alone and still too wide: cut the name.
            let spare = space.saturating_sub(span(lo, hi) - text.width());
            text = truncate(&text, spare.max(1));
        }
        let kind = if *is_active { Kind::Active } else { Kind::Tab };
        pieces.push(tab(text, kind, position));
    }
    if hi + 1 < tabs.len() {
        pieces.push(tab(after(hi), Kind::Tab, hi + 1));
    }
    pieces
}

/// Where the bar's pieces were drawn: each tab's columns and position, and
/// each button's columns.
pub type Regions = (Vec<(usize, usize, usize)>, Vec<(usize, usize, Button)>);

/// The bar as one styled line of `cols` columns, with the buttons at its
/// right end, and where its tabs and buttons are.
pub fn bar_line(
    pieces: &[Piece],
    colors: &BarColors,
    cols: usize,
    arrows: bool,
) -> (String, Regions) {
    // No background where there is no tab: the bar shows the terminal's own.
    let span = |text: &str, fg: PaletteColor, bg: Option<PaletteColor>, bold: bool| {
        styled_span(
            text,
            Style {
                fg: Some(fg),
                bg,
                bold,
                dim: false,
            },
        )
    };
    // A tab, or a button: with arrow glyphs, an arrow cut into its left
    // edge, the text, and an arrow out of its right edge, as Zellij draws
    // them; without, the text and a gap. The left arrow is drawn in reverse
    // video on the default background, so its point has the terminal's own
    // background, whatever that is.
    let tab = |line: &mut String, text: &str, fg: PaletteColor, bg: PaletteColor| {
        if arrows {
            line.push_str(&format!("\x1b[7;{}m{ARROW}\x1b[0m", color_code(bg, false)));
            line.push_str(&span(text, fg, Some(bg), true));
            line.push_str(&span(ARROW, bg, None, false));
        } else {
            line.push_str(&span(text, fg, Some(bg), true));
            line.push(' ');
        }
    };
    let mut line = String::new();
    let mut regions = Vec::new();
    let mut at = 0;
    for piece in pieces {
        let width = piece_width(&piece.text, piece.kind, arrows);
        if at + width > cols {
            break;
        }
        let text = format!(" {} ", piece.text);
        match piece.kind {
            Kind::Label => line.push_str(&span(&text, colors.label, None, true)),
            Kind::Active => tab(&mut line, &text, colors.active_text, colors.active),
            Kind::Tab | Kind::Button => tab(&mut line, &text, colors.tab_text, colors.tab),
        }
        if let Some(tab) = piece.tab {
            regions.push((at, at + width, tab));
        }
        at += width;
    }
    let width = buttons_width(arrows);
    let mut buttons = Vec::new();
    if at + width <= cols {
        line.push_str(&" ".repeat(cols - width - at));
        at = cols - width;
        for (button, text) in BUTTONS {
            let w = piece_width(text, Kind::Button, arrows);
            tab(&mut line, &format!(" {text} "), colors.tab_text, colors.tab);
            buttons.push((at, at + w, button));
            at += w;
        }
    } else if at < cols {
        line.push_str(&" ".repeat(cols - at));
    }
    (line, (regions, buttons))
}

impl State {
    pub fn update_bar(&mut self, event: Event) -> bool {
        match event {
            Event::PermissionRequestResult(_) => {
                set_selectable(false);
                true
            }
            Event::TabUpdate(tabs) => {
                self.bar.tabs = tabs;
                true
            }
            Event::ModeUpdate(info) => {
                self.bar.colors = BarColors::from_mode_info(&info);
                self.bar.arrows = !info.capabilities.arrow_fonts;
                self.bar.mode = info.mode;
                if let Some(name) = info.session_name {
                    self.bar.session = Some(name);
                }
                true
            }
            Event::Mouse(Mouse::LeftClick(_, col)) => {
                if let Some((_, _, button)) = self
                    .bar
                    .buttons
                    .iter()
                    .find(|(from, to, _)| (*from..*to).contains(&col))
                {
                    match button {
                        Button::Shell => self.open_bar_shell(),
                        Button::Agent => self.open_bar_agent(),
                    }
                } else if let Some((_, _, tab)) = self
                    .bar
                    .regions
                    .iter()
                    .find(|(from, to, _)| (*from..*to).contains(&col))
                {
                    switch_tab_to(*tab as u32 + 1);
                }
                false
            }
            Event::Mouse(Mouse::ScrollUp(_)) => {
                self.bar_step(1);
                false
            }
            Event::Mouse(Mouse::ScrollDown(_)) => {
                self.bar_step(-1);
                false
            }
            _ => false,
        }
    }

    /// The working directory of the focused terminal pane: the directory
    /// Zellij gives a new terminal pane. `None` when the focused pane is not
    /// a terminal.
    fn focused_cwd() -> Option<PathBuf> {
        match get_focused_pane_info() {
            Ok((_, pane @ PaneId::Terminal(_))) => get_pane_cwd(pane).ok(),
            _ => None,
        }
    }

    /// The `+` button: a shell, where a new pane would open, in the focused
    /// terminal's directory, or the session's when there is none.
    fn open_bar_shell(&self) {
        let cwd = Self::focused_cwd().unwrap_or_else(|| get_plugin_ids().initial_cwd);
        open_terminal(cwd);
    }

    /// The agent button: a pane running `agent_command` where a new pane
    /// would open, in the focused terminal's directory, which closes when
    /// the agent exits. The plugin API cannot open a pane that closes on
    /// exit, so the CLI does it.
    fn open_bar_agent(&self) {
        let Some(session) = self.bar.session.as_deref() else {
            return;
        };
        let argv = agent_pane_argv(
            session,
            Self::focused_cwd().as_deref().and_then(|p| p.to_str()),
            &self.bar.agent_command,
        );
        let argv: Vec<&str> = argv.iter().map(String::as_str).collect();
        run_command(&argv, BTreeMap::new());
    }

    /// The tab after (`1`) or before (`-1`) the active one, if there is one.
    fn bar_step(&self, by: isize) {
        let Some(active) = self.bar.tabs.iter().position(|t| t.active) else {
            return;
        };
        let target = active as isize + by;
        if (0..self.bar.tabs.len() as isize).contains(&target) {
            switch_tab_to(target as u32 + 1);
        }
    }

    pub fn render_bar(&mut self, cols: usize) -> Vec<String> {
        let label = team_label(self.bar.session.as_deref().unwrap_or_default());
        let mut tabs = self.bar.tabs.clone();
        tabs.sort_by_key(|t| t.position);
        let texts: Vec<(String, bool)> = tabs
            .iter()
            .map(|t| (tab_text(t, self.bar.mode), t.active))
            .collect();
        let mut pieces = bar_pieces(label, &texts, cols, self.bar.arrows);
        // Pieces name tabs by index; Zellij by position.
        for piece in &mut pieces {
            piece.tab = piece.tab.and_then(|i| tabs.get(i)).map(|t| t.position);
        }
        let (line, (regions, buttons)) = bar_line(&pieces, &self.bar.colors, cols, self.bar.arrows);
        self.bar.regions = regions;
        self.bar.buttons = buttons;
        vec![line]
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tabs(names: &[&str], active: usize) -> Vec<(String, bool)> {
        names
            .iter()
            .enumerate()
            .map(|(i, name)| (name.to_string(), i == active))
            .collect()
    }

    fn shown(pieces: &[Piece]) -> Vec<&str> {
        pieces.iter().map(|p| p.text.as_str()).collect()
    }

    #[test]
    fn the_bar_starts_with_the_team_and_keeps_the_active_tab_in_view() {
        // Everything fits: the label, then every tab.
        let all = bar_pieces("auth", &tabs(&["lead", "worker-1"], 1), 80, true);
        assert_eq!(shown(&all), ["auth", "lead", "worker-1"]);
        assert_eq!(all[0].kind, Kind::Label);
        assert_eq!((all[1].kind, all[1].tab), (Kind::Tab, Some(0)));
        assert_eq!((all[2].kind, all[2].tab), (Kind::Active, Some(1)));
        // No tabs yet: the label alone.
        assert_eq!(shown(&bar_pieces("no-team", &[], 80, true)), ["no-team"]);

        // Too many: the active tab, the neighbours that fit, and how many
        // are left out on each side. A marker leads to the nearest of them.
        let names = ["first-one", "two", "three", "four", "five", "six"];
        // The buttons keep their 11 columns at the right end.
        let some = bar_pieces("auth", &tabs(&names, 2), 48 + 11, true);
        assert_eq!(
            shown(&some),
            ["auth", "\u{2190} +1", "two", "three", "four", "+2 \u{2192}"]
        );
        assert_eq!(some[1].tab, Some(0));
        assert_eq!(some[5].tab, Some(4));
        let first = bar_pieces("auth", &tabs(&names, 0), 30 + 11, true);
        assert_eq!(shown(&first), ["auth", "first-one", "+5 \u{2192}"]);
        // Space for the active tab only, and not all of its name.
        let cut = bar_pieces(
            "auth",
            &tabs(&["a-very-long-tab-name", "b"], 0),
            24 + 11,
            true,
        );
        assert_eq!(shown(&cut), ["auth", "a-ver\u{2026}", "+1 \u{2192}"]);
    }

    #[test]
    fn the_bar_fills_its_row_and_knows_where_its_tabs_and_buttons_are() {
        let colors = BarColors::from_mode_info(&ModeInfo::default());
        let plain = |line: &str| {
            // Drop the escape sequences.
            let mut out = String::new();
            let mut chars = line.chars();
            while let Some(c) = chars.next() {
                if c == '\x1b' {
                    for c in chars.by_ref() {
                        if c == 'm' {
                            break;
                        }
                    }
                } else {
                    out.push(c);
                }
            }
            out
        };
        let pieces = bar_pieces("auth", &tabs(&["lead", "w1"], 0), 40, true);
        let (line, (regions, buttons)) = bar_line(&pieces, &colors, 40, true);
        // Every tab and button has an arrow on either side.
        assert_eq!(
            plain(&line),
            format!(
                " auth {ARROW} lead {ARROW}{ARROW} w1 {ARROW}{}{ARROW} + {ARROW}{ARROW} \u{1f916} {ARROW}",
                " ".repeat(9)
            )
        );
        assert_eq!(plain(&line).width(), 40);
        // The left arrow is cut out of the tab: reverse video.
        assert!(line.contains("\x1b[7;"));
        // " auth " is 6 columns; "lead" takes 8 with its arrows, "w1" 6.
        assert_eq!(regions, [(6, 14, 0), (14, 20, 1)]);
        // The buttons take the last 11 columns: `+` 5, the robot 6.
        assert_eq!(buttons, [(29, 34, Button::Shell), (34, 40, Button::Agent)]);
        // Without arrow glyphs a tab, and a button, is followed by a gap.
        let (line, (regions, buttons)) = bar_line(&pieces, &colors, 40, false);
        assert!(!line.contains(ARROW));
        assert_eq!(regions, [(6, 13, 0), (13, 18, 1)]);
        assert_eq!(buttons, [(31, 35, Button::Shell), (35, 40, Button::Agent)]);
        assert!(plain(&line).ends_with(" +   \u{1f916}  "));
        // Too narrow for the buttons: the label alone, and no buttons.
        let narrow = bar_pieces("auth", &[], 10, true);
        let (line, (_, buttons)) = bar_line(&narrow, &colors, 10, true);
        assert_eq!(plain(&line), format!(" auth {}", " ".repeat(4)));
        assert!(buttons.is_empty());
    }

    #[test]
    fn the_agent_button_runs_claude_unless_told_otherwise() {
        let claude = agent_command(None);
        assert_eq!(
            agent_pane_argv("noc--auth", Some("/w"), &claude),
            [
                "zellij",
                "--session",
                "noc--auth",
                "action",
                "new-pane",
                "--close-on-exit",
                "--cwd",
                "/w",
                "--",
                "claude"
            ]
        );
        assert_eq!(
            agent_pane_argv("noc", None, &claude)[5..],
            ["--close-on-exit", "--", "claude"]
        );
        assert_eq!(agent_command(None), ["claude"]);
        assert_eq!(agent_command(Some("  ")), ["claude"]);
        assert_eq!(
            agent_command(Some(" claude  --model opus ")),
            ["claude", "--model", "opus"]
        );
    }

    #[test]
    fn a_tab_says_what_zellijs_own_bar_says() {
        let tab = |name: &str| TabInfo {
            name: name.to_string(),
            active: true,
            ..TabInfo::default()
        };
        assert_eq!(tab_text(&tab("lead"), InputMode::Normal), "lead");
        assert_eq!(tab_text(&tab(""), InputMode::RenameTab), "Enter name...");
        assert_eq!(tab_text(&tab("x\u{1b}[31m"), InputMode::Normal), "x[31m");
        let mut busy = tab("lead");
        busy.is_fullscreen_active = true;
        busy.is_sync_panes_active = true;
        assert_eq!(
            tab_text(&busy, InputMode::Normal),
            "lead (FULLSCREEN) (SYNC)"
        );
    }
}
