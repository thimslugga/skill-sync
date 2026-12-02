# AGENTS.md - Guidance for AI agents

## What this is

`skill_sync.py` is a single-file, stdlib-only Python 3.12+ CLI that keeps agent skill folders (`~/.agents/skills`, `~/.claude/skills`, `~/.kiro/skills`) in sync with one central source folder by maintaining **one symlink per skill** (a skill = a directory containing `SKILL.md`). The script uses a `uv run --script` shebang. Keep `dependencies = []` in its script metadata.

## Commands

```bash
uv run pytest                              # all tests (pythonpath/testpaths set in pyproject.toml)
uv run pytest tests/test_skill_sync.py::test_sync_is_idempotent   # single test
uv run ruff check . && uv run ruff format --check .                    # lint (rule set in pyproject.toml)
uv run pyrefly check                                    # strict preset, untyped defs allowed
./skill_sync.py -n -c config.example.toml sync           # dry run against the example config
```

`pyproject.toml` configures Ruff, pyrefly and pytest and lists the `dev` dependencies. The `[project]` table sets `requires-python`. The project has no build backend. Ruff enables a broad rule set and ignores `D`, `ANN` and `T201` (the CLI uses `print` for output). The McCabe complexity limit is 12. Where a rule must be suppressed, the existing style is `# noqa: CODE  # reason`.

## Architecture

Pipeline in `skill_sync.py`: **discover → validate/select → plan → apply**, with `main()` dispatching `sync | status | validate | watch`.

- **Plan/apply separation.** `build_plan` produces immutable `Action(kind, link, dest, detail)` objects (`Kind`: OK/CREATE/REPLACE/PRUNE/CONFLICT) without changing files. `sync` applies the plan. `status` and `--dry-run` report the planned actions. Add new behavior to the planner.
- **Ownership rule (the core invariant).** A link in a target is *managed* only if it is a symlink pointing into the source folder (`is_managed`, which checks both lexical and resolved paths to handle `/var/home` vs `/home` aliasing). If a real file, directory, or foreign symlink blocks a planned link, report `CONFLICT` and leave that path untouched. Pruning only ever removes managed links (including dangling ones and leftover `.skill-sync-tmp` links).
- **Atomic link swaps.** `apply_action` creates a temp symlink (`TMP_SUFFIX`) then `replace()`s it over the real name.
- **Whole-folder symlink targets** (target itself symlinks to source) are skipped with a warning in `plan_target`, since per-skill links can't be created there.
- **Frontmatter parsing is intentionally not YAML.** `read_frontmatter` is a minimal scalar/block-scalar reader to stay stdlib-only; `validate_skill` checks name (matches folder, `NAME_RE`, ≤64), description (≤1024) and compatibility (≤500). `unknown_fields` reports keys outside the spec as warnings only, never as errors. `strict` (on by default; `--no-strict` / `strict = false` turns it off) excludes invalid skills from the plan, which prunes their links.
- **Config precedence:** defaults < `$XDG_CONFIG_HOME/skill-sync/config.toml` < CLI flags (`resolve_config`). The config file is type-checked and unknown keys are an error. Boolean options use `BooleanOptionalAction` with `default=None` so "unset" is distinguishable from `False`.
- **Locking.** `sync_lock` uses `flock` on `<runtime_dir()>/skill-sync/lock` to serialize timer and `watch` syncs. Atomic swaps use temporary symlinks in the target folder because `rename` requires both paths to be on the same filesystem.
- **Runtime directory.** Following the [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir-spec/latest/), `runtime_dir()` uses an absolute `$XDG_RUNTIME_DIR`. Otherwise it uses `skill-sync-<uid>` under the system temporary directory after verifying the directory is private and owned by the current user. Warn if the value is relative, or if it is unset on a platform other than macOS.
- **Pulling from an upstream branch.** `git_pull` skips the pull and logs at INFO if the source is outside a work tree or the branch has no upstream. `run_git` uses `check=False` and sets `GIT_TERMINAL_PROMPT=0` to prevent credential prompts. If a pull fails or times out, `sync` logs a warning and continues with the files on disk.

### Exit codes

| Code | Meaning |
| ---- | ------- |
| 0 | Success or already in sync. |
| 1 | Drift in `status`, invalid skills in `validate`, or a failed action in `sync`. |
| 2 | Configuration or usage error, including `SkillSyncError`. |
| 3 (`EXIT_CONFLICT`) | In `sync` or `status`, only conflicts remain. An unmanaged path blocks a planned link. |

Code 1 takes precedence over code 3.

## Tests

`tests/test_skill_sync.py` imports the module as `skill_sync as ss` and drives `ss.main([...])` end-to-end against `tmp_path` via the `env` fixture (monkeypatched HOME/XDG). Prefer adding behavior tests through `main()` over calling internals. Git is faked by patching `subprocess.run` with the `fake_git` helper, which returns `CompletedProcess` results (the code no longer relies on `CalledProcessError`).

## contrib/

Deployment units, not code: systemd `skill-sync.{service,timer,path}` and a macOS launchd plist. They expect the script installed as `~/.local/bin/skill-sync`, and their watched source path (`PathChanged` / `WatchPaths`) is hard-coded and must be edited to match the user's `source`.
