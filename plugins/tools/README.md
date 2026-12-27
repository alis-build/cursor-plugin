# Alis Build

Connect Cursor to Alis Build through the `alis` CLI and workspace-aware build and deploy operations.

## What You Get

- A standing Define → Build → Deploy primer rule (`alwaysApply`) that gives Cursor the Alis Build mental model, the skills contract, and the CLI-first execution contract every session
- Description-triggered `discover` and `capture` rules: `discover` finds and loads the right registry skill when a request touches the platform — local-first (`alis skills suggest --json` probe, distinctive-score gate, registry search only on explicit asks); `capture` saves work just completed in the session as a reusable team skill (`alis skills capture`)
- A `sessionStart` hook that, when a session opens inside an Alis Build service folder (`~/alis.build/<org>/build|define/…`), injects the package id and a pointer to the matching definitions ⇄ implementation counterpart
- A `sessionStart` hook that refreshes cached catalogue metadata with `alis skills sync --cache-only`; it never installs or prunes native user skills
- Automatic Skill store suggestions are off by default. To enable them, set `ALIS_SUGGEST_ALWAYS=1` in the environment that starts Cursor. This passes prompt text, the conversation ID and the workspace path to the CLI, which can send eligible prompts to the Skill store. Unset the variable or set it to `0` or `off` to disable this hook. Local discovery and catalogue refresh work independently.
- By default the plugin approves `alis docs` and `alis help` with optional plain topic names, plus `alis --help`, `alis version` and `alis --version`. Cursor handles builds, deploys and other commands through its normal permission settings.
- When enabled, suggestions require `alis` 1.187.18 or later. Cursor collects the note when you submit a prompt and attaches it to the first tool result for that prompt.
- Four topic rules Cursor attaches when a matching file is in context: protobuf contracts (`*.proto`), a service's `infra/` Terraform, the `.playground/` folder, and dependency manifests (`go.mod`, `go.sum`, `package.json`)
- A `postToolUse` hook (`post-tool-use.sh`, which runs `warn-secrets.sh`) that looks for secret-looking values in every tool call's result and arguments (Stripe, GitHub, npm, PyPI, Linear, SendGrid, AWS, Google and Slack keys, connection strings with passwords, private keys, `NAME=value` lines whose upper-case name says secret, and every row an `alis environment … --reveal` printed). A hit cannot be unprinted, so the hook tells the agent which kinds landed, not to repeat them, and to tell you they need rotating (`additional_context`, Cursor's only channel there). Values never appear in the warning, and a value already warned about in the conversation (hashes under `~/.alis/cursor-secrets-seen/<conversation>`) is not warned about again. The scanner and Cursor payload mapping live in the `alis` binary

## Approval settings

To replace the defaults, set `ALIS_ALLOWED_SUBCMDS` to a space-separated list such as `docs help version`. A grant applies to the whole named subcommand, including operations that can change state. Review existing lists when upgrading. Restart Cursor after changing these settings.

The `beforeShellExecution` hook requests confirmation for explicit approval flags, production confirmation, secret reveals, environment variable access, refresh, destroy and unset, and block removals using `--yes`. Complex shell commands and redirects follow Cursor's own permission settings. Cursor records pending commands locally at `~/.alis/agent-approval.json` for auditing. The CLI treats this record as informational.

## Primer sync

The DBD primer rule body (`rules/dbd-primer.mdc`) is synced from the canonical primer in the
Alis Build Claude Code plugin v0.21.0
(`claude-plugin/plugins/alis-build/context/dbd-primer.md`) — the condensed rewrite whose
Executing DBD section carries the `--json` stdout/stderr contract, the
`alis operations wait` no-sleep rule, and the no-hand-edited-pins rule alongside
"Diagnose before re-running" and the `.playground` hidden+gitignored gotcha. Local
differences are limited to the rule frontmatter and the Skills section naming the
`discover` / `capture` rules (Claude names `alis:discover` / `alis:capture`
skills). Sync the body on each claude-plugin primer release.

One Claude-plugin behaviour is deliberately not ported: Claude ships the primer through a
workspace-gated `SessionStart` hook (full primer inside `~/alis.build/…`, a short digest
elsewhere, nothing without the CLI). Cursor delivers the primer as an `alwaysApply` rule,
and rule frontmatter (`description`, `globs`, `alwaysApply`) cannot test where the
workspace lives on disk — `globs` matches files referenced in context, not the workspace
path — and `hooks.json` events cannot enable or disable a rule. The primer therefore stays
ungated on Cursor and applies in every session.

## Before You Start

You need:

- Cursor with plugin support
- The `alis` CLI installed, on your `PATH`, and signed in (`alis login`)
- An Alis Build account with access to the build environments and products you want to use

## Use It

After installing, ask Cursor to use Alis Build — just describe what you want:

```text
Add a search endpoint to my orders service.
```

```text
Use Alis Build to list the build environments I can access.
```

```text
Use Alis Build to inspect the current workspace, product, active neurons, and recent build status.
```

```text
Use Alis Build to review the latest failed build or deploy logs and suggest the next action.
```

## Workflow Rules

This plugin includes description-triggered Cursor rules for Alis Build workflows:

- **`discover`** — finds and loads the right Alis Build skill for what you want to do — local-first: it probes the local catalogue (`alis skills suggest --json`, ~40ms, no network), loads a registry skill only on a distinctive match, and stays quiet otherwise (`alis skills search` is reserved for explicit "find me a skill" asks). Cursor applies it when your request touches the platform — describe the goal in your own words; no wake word is needed. It does not fire on generic coding (Makefiles, ordinary bugs, tests, git) just because you are inside a workspace.
- **`capture`** — turns work just completed in the session into a reusable skill for your team. Say "capture this as a skill" (or "make this a skill" / "skillify this").
- **`frontend-preview`** — shows a service's web frontend in the browser the agent's own tools drive and checks it there (`alis preview --json` for the address, then Cursor's browser or a Playwright MCP to inspect, click and read the console in the user's own browser). The CLI installs and launches nothing; on a workstation the shell's Chrome pane shows the browser the agent drives. Never used for logs or operation status.
- **`getting-started`** — say "Use the getting-started skill to help me get started on Alis Build."

## Troubleshooting

The plugin uses native hook protocol 1 in the `alis` binary. Upgrade the CLI
first with `alis upgrade`; `alis hooks capabilities` must report `"protocol":1`.
Restart the coding agent after updating. Python is not a runtime dependency.
Older CLIs receive one startup upgrade notice; optional native checks wait for
the upgrade, and existing handoff claims remain fenced by the compatibility
adapter. Bash and `jq` are still used by the other plugin hooks.

If the rules or hooks do not take effect, confirm the plugin install completed and reload Cursor.

If `alis` commands fail with an auth error, run `alis login` (or `alis authorise <org>.<product>` for git/package credentials) and retry.

## Workstation handoff in herdr

The `handoff` rule opens and monitors existing Alis handoffs with `open <id>` and
`status <id> --watch`. Herdr groups a product in a space such as `alis.os`, a
service in a tab such as `cli.v1`, and each continuation in its own pane. Native
Claude/OpenCode sessions resume with “Continue where you left off.” Codex and
Antigravity CLI sessions require an explicit summary choice.

**Automatic Cursor transfer is not supported in this release**, including the
coordinator's summary mode. For Cursor work, the rule can prepare a short manual
continuation note with the next step and exact active Alis operation IDs. That
note does not transfer files, migrate processes, or start a remote session.
The capability manifest therefore advertises no Cursor transfer modes.

Start supported transfers inside the corresponding source agent with its matching
Alis plugin. Keep the laptop awake until `safe_to_close: true`; upload or pane
creation alone is insufficient. The remote continuation survives closing its
browser terminal. Matching CLI and workstation runtime releases are required.
