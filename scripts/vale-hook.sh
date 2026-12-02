#!/bin/sh
set -eu

# The commit-msg stage supplies the message path. Git generates these subjects.
if [ "$#" -eq 1 ]; then
    case "$(sed -n '1p' "$1")" in
        'Merge '* | 'Revert '* | 'Reapply '* | 'fixup! '* | 'squash! '* | 'amend! '*) exit 0 ;;
        *) : ;;
    esac
fi

# Vale 3.28 lacks sync --if-needed. Refresh on first use or a config change.
styles=.github/styles
if ! cmp -s .vale.ini "${styles}/.synced-config"; then
    uv run --locked vale --no-global sync
    cp .vale.ini "${styles}/.synced-config"
fi

if [ "$#" -eq 1 ]; then
    exec uv run --locked vale --no-global --path=COMMIT_EDITMSG < "$1"
fi
exec uv run --locked vale --no-global README.md AGENTS.md
