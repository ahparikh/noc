//! Starting an agent in a team from the panel (`a`): the picker, which asks
//! for a repository, and `noc spawn`.

use crate::app::ZellijNoc;
use crate::model::{unix_seconds, Agent, Workspace};
use crate::panel::Intent;
use crate::panes::compact_error;
use crate::{ctx, State, KEY_TITLE};
use std::collections::BTreeMap;
use zellij_tile::prelude::*;

pub const CTX_SPAWN: &str = "spawn-agent";

/// A place one agent works in: the repository's main checkout, never a
/// linked worktree, or the agent's folder when it is in no repository.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Place {
    team: String,
    path: String,
    git: bool,
    used: i64,
}

/// A row of the picker.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Choice {
    pub name: String,
    pub path: String,
    pub git: bool,
    /// How many of the team's agents work there.
    pub agents: usize,
}

/// The picker. The row after the last choice is "other path".
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NewAgent {
    /// Empty for no team.
    pub team: String,
    pub choices: Vec<Choice>,
    pub index: usize,
    /// Start in the main checkout, not in a new worktree.
    pub checkout: bool,
    /// The other path, while it is typed.
    pub typing: Option<String>,
}

fn main_checkout(workspace: &Workspace) -> Option<(String, bool)> {
    let git_dir = workspace.common_git_dir.trim().trim_end_matches('/');
    if let Some(root) = git_dir.strip_suffix("/.git").filter(|r| !r.is_empty()) {
        return Some((root.to_string(), true));
    }
    if workspace.worktree_name().is_some() {
        // Another agent's worktree, of a repository with no main checkout.
        return None;
    }
    let path = workspace.changes_directory();
    (!path.is_empty()).then(|| (path, workspace.is_git()))
}

pub fn places(agents: &[Agent]) -> Vec<Place> {
    agents
        .iter()
        .filter_map(|agent| {
            let (path, git) = main_checkout(agent.workspace.as_ref()?)?;
            Some(Place {
                team: agent.team_name().to_string(),
                path,
                git,
                used: agent.recency().and_then(unix_seconds).unwrap_or(0),
            })
        })
        .collect()
}

/// The team's places, then everyone else's, each the last used first.
fn choices(places: &[Place], team: &str) -> Vec<Choice> {
    let mut by_path: BTreeMap<&str, (usize, i64, bool)> = BTreeMap::new();
    for place in places {
        let here = place.team == team;
        let entry = by_path.entry(&place.path).or_insert((0, 0, place.git));
        if here && entry.0 == 0 {
            // Only the team's own use orders the team's places.
            entry.1 = place.used;
        } else if here || entry.0 == 0 {
            entry.1 = entry.1.max(place.used);
        }
        entry.0 += usize::from(here);
        entry.2 |= place.git;
    }
    let mut rows: Vec<_> = by_path.into_iter().collect();
    rows.sort_by_key(|(_, (agents, used, _))| (*agents == 0, std::cmp::Reverse(*used)));
    rows.into_iter()
        .map(|(path, (agents, _, git))| Choice {
            name: path.rsplit('/').next().unwrap_or(path).to_string(),
            path: path.to_string(),
            git,
            agents,
        })
        .collect()
}

impl NewAgent {
    /// The choice selected; `None` on "other path".
    pub fn selected(&self) -> Option<&Choice> {
        self.choices.get(self.index)
    }
}

impl ZellijNoc {
    /// The team `a` acts on: the selected session's while the Teams section
    /// has the keys, otherwise the selected row's. Empty is no team, which
    /// is also what an empty list gives.
    fn team_for_new_agent(&self) -> Option<String> {
        if let Some(session) = self.focused_session() {
            return Some(self.session_team(&session.name).to_string());
        }
        if self.items.is_empty() && !self.flat {
            return Some(String::new());
        }
        self.selected_team()
    }

    /// `a`: open the picker for the selected team.
    pub fn begin_new_agent(&mut self) {
        let Some(team) = self.team_for_new_agent() else {
            self.set_notice("select a team or an agent first");
            return;
        };
        self.close_help();
        self.close_info();
        self.notice = None;
        self.action_problem = None;
        self.new_agent = Some(NewAgent {
            choices: choices(&self.places, &team),
            team,
            index: 0,
            checkout: false,
            typing: None,
        });
    }
}

/// Keys while the picker is open: it takes them all.
pub fn handle_key(app: &mut ZellijNoc, key: &KeyWithModifier) -> Option<Intent> {
    let ctrl = key.key_modifiers.contains(&KeyModifier::Ctrl);
    let alt = key.key_modifiers.contains(&KeyModifier::Alt);
    let picker = app.new_agent.as_mut()?;
    let dir = if let Some(text) = picker.typing.as_mut() {
        match key.bare_key {
            BareKey::Esc => picker.typing = None,
            BareKey::Backspace => {
                text.pop();
            }
            BareKey::Char('u') if ctrl => text.clear(),
            BareKey::Char(c) if !ctrl && !alt => text.push(c),
            BareKey::Enter => {
                let path = text.trim().to_string();
                // The plugin has no folder a relative path could start from.
                if path.starts_with('/') || path == "~" || path.starts_with("~/") {
                    return Some(start(app, path));
                }
                app.set_notice("a path starts with / or ~/");
            }
            _ => {}
        }
        return None;
    } else {
        match key.bare_key {
            BareKey::Esc => {
                app.new_agent = None;
                app.set_notice("new agent cancelled");
                return None;
            }
            BareKey::Char('j') | BareKey::Down => {
                picker.index = (picker.index + 1).min(picker.choices.len());
                return None;
            }
            BareKey::Char('k') | BareKey::Up => {
                picker.index = picker.index.saturating_sub(1);
                return None;
            }
            BareKey::Char('m') if !ctrl && !alt => {
                picker.checkout = !picker.checkout;
                return None;
            }
            BareKey::Enter => match picker.selected() {
                Some(choice) => choice.path.clone(),
                None => {
                    picker.typing = Some("~/".to_string());
                    return None;
                }
            },
            _ => return None,
        }
    };
    Some(start(app, dir))
}

/// Close the picker and start the agent. A search ends, since its results
/// would not hold the new agent.
fn start(app: &mut ZellijNoc, dir: String) -> Intent {
    let picker = app.new_agent.take();
    let (team, checkout) = picker.map(|p| (p.team, p.checkout)).unwrap_or_default();
    app.search = None;
    app.set_notice(format!("starting an agent in {}\u{2026}", label(&team)));
    Intent::Spawn {
        team,
        dir,
        worktree: !checkout,
    }
}

/// What a team is called; `no-team` for the empty name.
pub fn label(team: &str) -> &str {
    if team.is_empty() {
        crate::guest::NO_TEAM
    } else {
        team
    }
}

/// `noc spawn` for a session that waits for its first prompt.
pub fn spawn_argv<'a>(
    noc_bin: &'a str,
    team: &'a str,
    dir: &'a str,
    worktree: bool,
) -> Vec<&'a str> {
    let team = if team.is_empty() { "none" } else { team };
    let mut argv = vec![
        noc_bin,
        "spawn",
        "--no-prompt",
        "--team",
        team,
        "--dir",
        dir,
    ];
    if worktree {
        argv.push("--worktree");
    }
    argv
}

impl State {
    pub fn spawn_agent(&mut self, team: &str, dir: &str, worktree: bool) {
        let mut context = ctx(CTX_SPAWN);
        context.insert(KEY_TITLE.to_string(), team.to_string());
        run_command(
            &spawn_argv(&self.config.noc_bin, team, dir, worktree),
            context,
        );
    }

    /// `noc spawn` prints the new agent's id. The agent is opened from the
    /// first snapshot that has it.
    pub fn on_spawn_result(
        &mut self,
        exit: Option<i32>,
        stdout: &[u8],
        stderr: &[u8],
        context: &BTreeMap<String, String>,
    ) -> bool {
        let id = String::from_utf8_lossy(stdout).trim().to_string();
        if exit == Some(0) && !id.is_empty() {
            let team = context.get(KEY_TITLE).map(String::as_str).unwrap_or("");
            self.app
                .set_notice(format!("started an agent in {}", label(team)));
            self.spawned.push(id);
        } else {
            let detail = compact_error(&String::from_utf8_lossy(stderr));
            self.app.set_notice("could not start it; i says why");
            self.app.action_problem = Some(if detail.is_empty() {
                "noc spawn failed".to_string()
            } else {
                detail
            });
        }
        self.on_registry_changed();
        true
    }

    /// After a snapshot: open an agent started from here, as `Enter` does.
    pub fn open_spawned(&mut self) {
        let Some(at) = self
            .spawned
            .iter()
            .position(|id| self.app.find_agent(id).is_some())
        else {
            return;
        };
        let id = self.spawned.remove(at);
        self.app.focus_agents();
        self.app.select_agent(&id);
        if let Some(agent) = self.app.find_agent(&id).cloned() {
            self.guest_open_agent(&agent);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::app::{Config, GroupBy, ListItem, Transport};
    use crate::model::parse_snapshot;
    use crate::panel::process_key;

    fn agent(id: &str, team: &str, at: u32, workspace: &str) -> String {
        format!(
            r#"{{"id":"{id}","provider":"claude","live_state":"live","bucket":"working",
            "display_state":"working","team":"{team}","last_activity_at":"2026-09-24T11:{at:02}:00Z",
            "workspace":{workspace}}}"#
        )
    }

    fn worktree(repo: &str, name: &str) -> String {
        format!(
            r#"{{"path":"{repo}/.claude/worktrees/{name}/sub","root_path":"{repo}/.claude/worktrees/{name}",
            "kind":"worktree","common_git_dir":"{repo}/.git"}}"#
        )
    }

    fn list(agents: &[String]) -> crate::model::AgentList {
        parse_snapshot(&format!(
            r#"{{"schema_version":1,"generated_at":"2026-09-24T12:00:00Z","agents":[{}]}}"#,
            agents.join(",")
        ))
        .unwrap()
    }

    fn app() -> ZellijNoc {
        let mut app = ZellijNoc::new(Config::default());
        app.group_by = GroupBy::Team;
        app.apply_snapshot(
            list(&[
                agent("a1", "auth", 10, &worktree("/code/api", "one")),
                agent("a2", "auth", 20, &worktree("/code/api", "two")),
                agent(
                    "a3",
                    "auth",
                    30,
                    r#"{"path":"/code/web/src","root_path":"/code/web","kind":"main_checkout","common_git_dir":"/code/web/.git"}"#,
                ),
                // Someone else's later use does not move a team's own place.
                agent("b1", "billing", 50, &worktree("/code/api", "three")),
                agent("b2", "billing", 40, &worktree("/code/money", "x")),
                agent("c1", "", 45, r#"{"path":"/home/me/notes","kind":"directory"}"#),
                // A worktree of a bare repository offers nothing.
                agent(
                    "c2",
                    "",
                    46,
                    r#"{"path":"/w/x","root_path":"/w/x","kind":"worktree","common_git_dir":"/srv/x.git"}"#,
                ),
            ]),
            Transport::Poll,
        );
        app
    }

    fn press(app: &mut ZellijNoc, key: BareKey) -> Option<Intent> {
        process_key(app, &KeyWithModifier::new(key)).1
    }

    fn paths(app: &ZellijNoc) -> Vec<(&str, usize, bool)> {
        let picker = app.new_agent.as_ref().unwrap();
        picker
            .choices
            .iter()
            .map(|c| (c.path.as_str(), c.agents, c.git))
            .collect()
    }

    #[test]
    fn the_picker_lists_the_teams_repositories_first_and_never_a_worktree() {
        let mut app = app();
        assert!(app.select_agent("a1"));
        press(&mut app, BareKey::Char('a'));
        assert_eq!(app.new_agent.as_ref().unwrap().team, "auth");
        assert_eq!(
            paths(&app),
            [
                ("/code/web", 1, true),
                ("/code/api", 2, true),
                ("/home/me/notes", 0, false),
                ("/code/money", 0, true),
            ]
        );
    }

    #[test]
    fn a_works_on_a_heading_an_agent_and_a_row_of_the_teams_section() {
        let mut app = app();
        let team = |app: &ZellijNoc| app.new_agent.as_ref().map(|p| p.team.clone());
        let heading = app
            .items
            .iter()
            .position(|i| matches!(i, ListItem::Team { team: 1, .. }))
            .unwrap();
        app.selected_index = heading;
        press(&mut app, BareKey::Char('a'));
        assert_eq!(team(&app).as_deref(), Some("billing"));
        press(&mut app, BareKey::Esc);
        assert_eq!(team(&app), None);
        assert_eq!(app.notice.as_deref(), Some("new agent cancelled"));

        // Grouped by status, an agent still stands for its team.
        app.toggle_group_by();
        app.select_agent("a2");
        press(&mut app, BareKey::Char('a'));
        assert_eq!(team(&app).as_deref(), Some("auth"));
        press(&mut app, BareKey::Esc);

        app.set_sessions(
            &["noc--auth".into(), "noc--empty".into(), "noc".into()],
            "noc",
        );
        press(&mut app, BareKey::Tab);
        for (name, want) in [("noc--empty", "empty"), ("noc", "")] {
            app.session_index = app.sessions.iter().position(|s| s.name == name).unwrap();
            press(&mut app, BareKey::Char('a'));
            assert_eq!(team(&app).as_deref(), Some(want));
            press(&mut app, BareKey::Esc);
        }
    }

    #[test]
    fn enter_starts_in_a_new_worktree_and_m_in_the_main_checkout() {
        let mut app = app();
        app.select_agent("a1");
        press(&mut app, BareKey::Char('a'));
        press(&mut app, BareKey::Char('j'));
        assert_eq!(
            press(&mut app, BareKey::Enter),
            Some(Intent::Spawn {
                team: "auth".into(),
                dir: "/code/api".into(),
                worktree: true
            })
        );
        assert!(app.new_agent.is_none());
        press(&mut app, BareKey::Char('a'));
        press(&mut app, BareKey::Char('m'));
        assert_eq!(
            press(&mut app, BareKey::Enter),
            Some(Intent::Spawn {
                team: "auth".into(),
                dir: "/code/web".into(),
                worktree: false
            })
        );
        assert_eq!(
            spawn_argv("noc", "auth", "/r", true),
            [
                "noc",
                "spawn",
                "--no-prompt",
                "--team",
                "auth",
                "--dir",
                "/r",
                "--worktree"
            ]
        );
        assert_eq!(
            spawn_argv("noc", "", "/r", false),
            [
                "noc",
                "spawn",
                "--no-prompt",
                "--team",
                "none",
                "--dir",
                "/r"
            ]
        );
    }

    #[test]
    fn another_path_is_typed_and_must_be_absolute() {
        let mut app = app();
        app.select_agent("a1");
        press(&mut app, BareKey::Char('a'));
        for _ in 0..9 {
            press(&mut app, BareKey::Down);
        }
        assert_eq!(press(&mut app, BareKey::Enter), None);
        let typed = |app: &ZellijNoc| app.new_agent.as_ref().unwrap().typing.clone();
        assert_eq!(typed(&app).as_deref(), Some("~/"));
        press(&mut app, BareKey::Backspace);
        press(&mut app, BareKey::Backspace);
        for c in "jam".chars() {
            press(&mut app, BareKey::Char(c));
        }
        assert_eq!(press(&mut app, BareKey::Enter), None);
        assert_eq!(app.notice.as_deref(), Some("a path starts with / or ~/"));
        // Esc goes back to the list, and only then closes it.
        press(&mut app, BareKey::Esc);
        assert_eq!(typed(&app), None);
        press(&mut app, BareKey::Enter);
        press(&mut app, BareKey::Char('x'));
        assert!(matches!(
            press(&mut app, BareKey::Enter),
            Some(Intent::Spawn { dir, .. }) if dir == "~/x"
        ));
    }

    #[test]
    fn a_search_does_not_narrow_the_repositories_and_ends_with_the_start() {
        let mut app = app();
        app.begin_search();
        let search = app.search.as_mut().unwrap();
        search.text = "a1".into();
        search.typing = false;
        app.apply_snapshot(
            list(&[agent("a1", "auth", 10, &worktree("/code/api", "one"))]),
            Transport::Poll,
        );
        press(&mut app, BareKey::Char('a'));
        assert_eq!(paths(&app).len(), 4);
        press(&mut app, BareKey::Enter);
        assert!(app.search.is_none());
    }

    #[test]
    fn an_empty_list_starts_an_agent_in_no_team_and_a_section_row_asks_for_one() {
        let mut empty = ZellijNoc::new(Config::default());
        press(&mut empty, BareKey::Char('a'));
        assert_eq!(empty.new_agent.as_ref().unwrap().team, "");
        assert_eq!(press(&mut empty, BareKey::Enter), None);
        assert!(empty.new_agent.as_ref().unwrap().typing.is_some());

        let mut app = app();
        app.items = vec![ListItem::QuietTeams {
            count: 1,
            expanded: false,
        }];
        app.selected_index = 0;
        press(&mut app, BareKey::Char('a'));
        assert!(app.new_agent.is_none());
        assert_eq!(
            app.notice.as_deref(),
            Some("select a team or an agent first")
        );
    }
}
