import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
INSTALLER = ROOT / "scripts" / "install.sh"


@pytest.fixture
def install_env(tmp_path: Path) -> dict[str, str]:
    """Provide a Python-only PATH and keep all installation state under tmp_path."""
    tools = tmp_path / "tools"
    tools.mkdir()
    for tool in ("sh", "dirname", "cp", "mkdir", "mktemp", "rm", "sed", "mv", "chmod"):
        path = shutil.which(tool)
        assert path is not None
        (tools / tool).symlink_to(path)
    (tools / "python3").symlink_to(sys.executable)
    return {**os.environ, "HOME": str(tmp_path), "PATH": str(tools), "INSTALL_DIR": ""}


def test_checkout_install(tmp_path: Path, install_env: dict[str, str]) -> None:
    run = subprocess.run(  # noqa: S603  # repo installer
        [INSTALLER], cwd=tmp_path, env=install_env, capture_output=True, text=True, check=True
    )
    assert run.stdout.startswith("\n  skill-sync installer\n\n:: Copying")
    assert "\n  Get started:\n    skill-sync --help" in run.stdout
    assert "\x1b" not in run.stdout
    installed = tmp_path / ".local/bin/skill-sync"
    result = subprocess.run(  # noqa: S603  # installed copy
        [installed, "--help"], env=install_env, capture_output=True, text=True, check=True
    )
    assert "validate" in result.stdout
    assert (
        installed.read_bytes().partition(b"\n")[2]
        == (ROOT / "skill_sync.py").read_bytes().partition(b"\n")[2]
    )


def test_failed_download_preserves_install(tmp_path: Path, install_env: dict[str, str]) -> None:
    install_env["INSTALL_DIR"] = str(tmp_path / "custom bin")
    installed = Path(install_env["INSTALL_DIR"]) / "skill-sync"
    installed.parent.mkdir()
    installed.write_text("previous installation\n")
    curl = tmp_path / "tools/curl"
    curl.write_text('#!/bin/sh\nprintf partial > "$4"\nexit 1\n')
    curl.chmod(0o755)

    result = subprocess.run(  # noqa: S603  # local shell and installer
        [tmp_path / "tools/sh"],
        input=INSTALLER.read_text(),
        cwd=ROOT,
        env=install_env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode != 0
    assert "Could not download" in result.stderr
    assert installed.read_text() == "previous installation\n"
    assert list(installed.parent.iterdir()) == [installed]
