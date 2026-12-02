# skill-sync

Keep every agent's skills folder in sync with one central folder.

`skill-sync` keeps one symlink per skill in each agent's skills folder
(`~/.claude/skills`, `~/.kiro/skills`, `~/.agents/skills`, and so on), all pointing
into the same source folder. A skill is a directory that contains a `SKILL.md`.
Add, rename, or delete a skill in the source, run `skill-sync`, and every agent
sees the change.

The CLI is one Python file and requires only Python 3.12 or later.

## Why per-skill links

Linking whole folders is simpler, but some agents (Claude Code) have not reliably
found skills through a folder-level symlink. None of them scan more than one level
deep into a linked bundle. One symlink per skill works everywhere.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/thimslugga/skill-sync/main/scripts/install.sh | sh
```

From a checkout, run `./scripts/install.sh` to install the local copy. Both
commands install to `~/.local/bin/skill-sync`. Set `INSTALL_DIR` to choose
another directory. The installer uses `uv` if available. Otherwise it sets
the installed script to run with `python3` (3.12 or later).

## Quick start

1. Create `~/.config/skill-sync/config.toml`. Start from
   [`config.example.toml`](config.example.toml):

   ```toml
   source = "~/.local/agents/skills"
   targets = ["~/.claude/skills", "~/.kiro/skills", "~/.agents/skills"]
   pull = true
   ```

2. Preview, then apply:

   ```bash
   skill-sync -n sync   # dry run: print what would change
   skill-sync sync      # create, repair and prune links
   ```

## Commands

| Command    | What it does                                                     |
| ---------- | ---------------------------------------------------------------- |
| `sync`     | Create, repair and prune links. This is the default command.     |
| `status`   | Show drift without changing anything.                            |
| `validate` | Check each `SKILL.md` frontmatter against the Agent Skills spec. |
| `watch`    | Run `sync` every `--interval` seconds (default 60) until stopped. |

### Options

| Option                         | Meaning                                                        |
| ------------------------------ | -------------------------------------------------------------- |
| `-c, --config FILE`            | Use this config file instead of the default.                   |
| `-s, --source DIR`             | Central folder that holds `<skill>/SKILL.md`.                  |
| `-t, --target DIR`             | Agent skills folder. Repeat for several.                       |
| `--pull / --no-pull`           | Run `git pull --ff-only` in the source before syncing.         |
| `--relative / --no-relative`   | Write relative symlinks instead of absolute ones.              |
| `--strict / --no-strict`       | Skip skills that fail validation and prune their links (on by default). |
| `-n, --dry-run`                | Show changes only.                                             |
| `--interval SECONDS`           | Time between passes for `watch`.                               |
| `-v, --verbose` / `-q, --quiet` | Also show unchanged links / show only warnings and errors.     |

## Configuration

Settings come from three places. A later one overrides an earlier one:
built-in defaults, then `$XDG_CONFIG_HOME/skill-sync/config.toml`
(`~/.config/skill-sync/config.toml` if unset), then command-line flags.

| Key        | Type            | Default                                                     |
| ---------- | --------------- | ----------------------------------------------------------- |
| `source`   | string          | none (required, from the file or `--source`)                |
| `targets`  | list of strings | `~/.agents/skills`                                         |
| `pull`     | boolean         | `false`                                                     |
| `relative` | boolean         | `false`                                                     |
| `strict`   | boolean         | `true`                                                      |

Paths may use `~` and `$VARS`. Unknown keys and wrong types are errors.

`~/.agents/skills` is read by Codex, pi, Gemini CLI, and Copilot CLI. Do not also
list their own folders, or those agents see every skill twice.

## What it will and will not touch

A link is **managed** only if it is a symlink that points into the source folder.

- Managed links are created, repaired, and removed when their skill disappears.
  This includes dangling links and leftover `.skill-sync-tmp` links.
- Real files, real directories, and symlinks that point elsewhere are never changed
  or deleted. They are reported as `conflict` so you can clean them up yourself.
- If a target folder is itself a symlink to the whole source folder, it is skipped
  with a warning. Replace it with a real directory so per-skill links can exist.
- To replace a link, `sync` atomically renames a temporary symlink over the old
  one. During replacement, agents see either the old link or the new one.
- An unmanaged file, directory, or symlink at the temporary path is reported as
  a conflict and preserved. Managed temporary links are pruned before link swaps.

Example output:

```text
create   ~/.claude/skills/my-skill -> /home/me/.local/agents/skills/my-skill
prune    ~/.kiro/skills/old-skill  (no longer in source)
conflict ~/.agents/skills/other  (real file or directory in the way)
```

## Validation

`validate` (and every `sync`, as warnings) checks each skill:

- `name` is required and must match the folder name. Use up to 64 characters:
  lowercase letters and digits, with single hyphens between groups.
- `description` is present and at most 1024 characters.
- `compatibility`, if present, is at most 500 characters.

A frontmatter key outside the spec (`name`, `description`, `license`,
`allowed-tools`, `metadata`, `compatibility`) is only a warning. `--strict` does not
exclude a skill for it.

By default, `sync` warns and skips a skill that fails validation. It removes any
managed links for that skill. Set `strict = false` or pass `--no-strict` to link it anyway.

The frontmatter reader supports only scalars and block scalars. It uses the
Python standard library.

## Git pull

With `pull = true`, `sync` runs `git pull --ff-only` in the source first.

- If the source is not in a git work tree, or its branch has no upstream, the pull
  is skipped. Local-only skills are a normal setup.
- If a pull fails or times out (120 seconds), you get a warning and the sync
  continues with the files on disk.
- Git never prompts for credentials, so unattended runs cannot hang.

## Exit codes

| Code | Meaning                                                              |
| ---- | -------------------------------------------------------------------- |
| 0    | Success, or everything is in sync.                                   |
| 1    | Drift (`status`), invalid skills (`validate`), or failed actions.    |
| 2    | Configuration or usage error.                                        |
| 3    | Only conflicts remain: an unmanaged path is in the way.              |

When both apply, 1 takes precedence over 3.

## Running automatically

[`contrib/`](contrib) has ready-made units. They expect the script at
`~/.local/bin/skill-sync`.

### systemd (user units)

```bash
cp contrib/skill-sync.{service,timer,path} ~/.config/systemd/user/
# Edit PathChanged= in skill-sync.path to match your `source`.
systemctl --user enable --now skill-sync.timer skill-sync.path
```

The timer syncs 2 minutes after boot and every 15 minutes after that. The path
unit syncs when a skill is added, removed, or renamed in the source.

### macOS (launchd)

Use `contrib/com.github.thimslugga.skill-sync.plist`. Edit `WatchPaths` to match
your `source`.

### Anywhere else

```bash
skill-sync watch --interval 60
```

The interval must be finite and greater than zero. Use `--dry-run watch` to
preview each pass without pulling or changing skill links.

A file lock prevents concurrent syncs from a timer and `watch`. If
`$XDG_RUNTIME_DIR` is an absolute path, `sync` stores the lock at
`$XDG_RUNTIME_DIR/skill-sync/lock`. Otherwise it uses a private
`skill-sync-<uid>` directory in the system temporary folder.

On macOS, you can leave `XDG_RUNTIME_DIR` unset. Other platforms warn when it
is unset. A relative path triggers a warning on every platform.

## Development

The project uses [`uv`](https://docs.astral.sh/uv/) and [`just`](https://just.systems/).

```bash
uv sync                  # install dev dependencies
uv run pytest            # tests
uv run ruff check . && uv run ruff format --check .
uv run pyrefly check     # type check
uv run just check        # lint, format check, types and tests together
uv run just dry-run      # dry run against config.example.toml
```

Run `prek install` once per clone to enable the Git hooks. Vale checks new
commit messages against Conventional Commits. Before a push, Vale checks
`README.md` and `AGENTS.md` when either document, `.vale.ini`, or the
[project vocabulary](.github/styles/config/vocabularies/SkillSync/accept.txt) changes.
The first check downloads the pinned Vale styles.

Tests are in `tests/test_skill_sync.py`. They call `main([...])` against a
temporary directory with `HOME` and `XDG_*` redirected, and fake `git` by
patching `subprocess.run`.

Use only the Python standard library at runtime.
