"""Run each bundled installer against isolated home and project directories."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
ps = sys.argv[1] == "pwsh"
command = ([sys.argv[1], "-NoProfile", "-File", root / "install.ps1"]
           if ps else ["sh", root / "install.sh"])


def run(*args, fails=False):
    if ps:
        args = ["-" + arg[2:].replace("-", "") if arg.startswith("--") else arg
                for arg in args]
    result = subprocess.run([*command, *args], env=env, cwd=project,
                            capture_output=True, text=True)
    assert (result.returncode != 0) == fails, (args, result.stdout, result.stderr)
    return result.stdout


with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp) / "home with spaces"
    project = Path(tmp) / "project with spaces"
    config = home / "my config"
    home.mkdir()
    project.mkdir()
    env = dict(os.environ, HOME=str(home), USERPROFILE=str(home), XDG_CONFIG_HOME=str(config))
    target = project / ".agents/skills/blood-skill"
    user = home / ".agents/skills/blood-skill"
    assert "github-copilot" in run("--list-agents")
    run("-a", "claude,code", fails=True)
    run("-a", "cursor,", fails=True)
    assert not (home / ".claude").exists()
    run("--both", "--dry-run")
    assert not target.exists() and not user.exists()
    (home / ".cursor").mkdir()
    (config / "muse").mkdir(parents=True)
    detected = run("--detect", "--dry-run")
    assert "detected: cursor" in detected and "detected: muse" in detected
    run("-a", "muse-code", "--both")
    assert (user / "SKILL.md").is_file() and (target / "SKILL.md").is_file()
    run("-a", "muse", "--both", "--uninstall")
    args = ["--project", "."] if ps else ["--project"]
    out = run(*args, "-a", "github-copilot,cursor,muse,universal")
    assert out.count("install:") == 1
    assert (target / "SKILL.md").is_file() and not user.exists()
    assert "unchanged:" in run(*args, "-a", "pi")
    extra = target / "custom.txt"
    extra.write_text("keep")
    run(*args, "-a", "pi", fails=True)
    run(*args, "-a", "pi", "--uninstall", fails=True)
    assert extra.read_text() == "keep"
    if not ps:
        # Simulate a failed copy during a forced update.
        fake = home / "bin"
        fake.mkdir()
        (fake / "cp").write_text("#!/bin/sh\nexit 1\n")
        (fake / "cp").chmod(0o755)
        env["PATH"] = str(fake) + os.pathsep + os.environ["PATH"]
        run(*args, "-a", "pi", "--force", fails=True)
        assert extra.read_text() == "keep"
        env["PATH"] = os.environ["PATH"]
    run(*args, "-a", "pi", "--force")
    assert not extra.exists()
    run("--global", "-a", "codex")
    assert user.exists() and not (home / ".claude").exists()
    run("--both", "--project", str(project))
    bases = [home / ".gemini/config", config / "opencode", project / ".opencode"]
    for folder in (home, project):
        bases.extend(folder / name for name in (".claude", ".agents", ".gemini", ".continue", ".trae"))
    for base in bases:
        assert (base / "skills/blood-skill/examples/main.blood").is_file(), base
    run("--both", "--uninstall", "--dry-run")
    assert user.exists() and target.exists()
    run("--both", "--uninstall")
    assert all(not (base / "skills/blood-skill").exists() for base in bases)
    if os.name != "nt":
        target.symlink_to(home, target_is_directory=True)
        run(*args, "-a", "pi", "--force", fails=True)
        assert target.is_symlink()
        target.unlink()
        redirected = project / ".agents"
        redirected.rename(project / "original")
        redirected.symlink_to(home, target_is_directory=True)
        run(*args, "-a", "pi", fails=True)
        assert not (home / "skills").exists()
print("Installer checks passed")
