#!/usr/bin/env python3
"""Report what this machine's setup lacks compared with the skills checkout this file lives in.

memory_sync.py runs it at session start, after pulling the checkout. A pull updates what a skill says,
but links, copied jail files and settings are set up by hand on each machine. This only reports; it
never links, copies or edits. Silent when there is nothing to say.
"""

import os
import re
from pathlib import Path

HOME = Path.home()
SKILLS = Path(os.environ.get("SKILLS_DIR", Path(__file__).resolve().parents[2]))
SCRIPT = re.compile(r"(?<![\w.~/$-])(?:~|\$HOME)?/(?:[\w.-]+/)*skills/[\w./-]+\.(?:sh|py)\b")


def links(folder):
    """Skills that are not linked from an agent's skills folder, and links that lead nowhere."""
    if not folder.is_dir():
        return
    for skill in sorted(path.parent for path in SKILLS.glob("*/SKILL.md")):
        here = folder / skill.name
        if here.is_symlink() and not here.exists():
            continue  # reported below
        if not here.exists():
            yield f"{skill.name} is not linked in {folder}"
        elif here.resolve() != skill.resolve():
            yield f"{here} is not this checkout's {skill.name}"
    for here in sorted(folder.iterdir()):
        if here.is_symlink() and not here.exists():
            yield f"{here} is a link to nothing"


def entries(path):
    lines = (line.partition("#")[0].strip().rstrip("/") for line in path.read_text().splitlines())
    return {line for line in lines if line}


def jails():
    """Installed copies that differ from chevron/jail. Extra protected paths are a machine's own."""
    source = SKILLS / "chevron" / "jail"
    if not (HOME / ".local/bin/pi-jail").exists():
        return  # this machine doesn't delegate
    pairs = [(source / name, HOME / ".local/bin" / name)
             for name in ("pi-jail", "vibe-jail", "claude-jail", "agy-jail", "jail_files.py", "vibe-budget")]
    pairs += [(path, HOME / ".pi/agent/extensions" / path.name)
              for path in sorted(source.glob("extensions/*.ts"))]
    for ours, installed in pairs:
        if ours.exists() and not (installed.exists() and installed.read_bytes() == ours.read_bytes()):
            yield f"{installed} is missing or differs from {ours}"
    for ours in sorted(source.glob("protect/*/*")):
        installed = HOME / ".config/pi-jail/protect" / ours.relative_to(source / "protect")
        missing = entries(ours) - (entries(installed) if installed.exists() else set())
        if missing:
            yield f"{installed} does not protect {', '.join(sorted(missing))}"


def settings(path):
    """Scripts in a skills checkout that a settings file names but that don't exist."""
    if not path.is_file():
        return
    for name in sorted(set(SCRIPT.findall(path.read_text()))):
        if not Path(re.sub(r"^(~|\$HOME)", str(HOME), name)).exists():
            yield f"{path} names {name}, which does not exist"


def main():
    found = [*links(HOME / ".claude/skills"), *links(HOME / ".agents/skills"), *jails(),
             *settings(HOME / ".claude/settings.json"), *settings(HOME / ".codex/hooks.json")]
    if found:
        print("This machine's skills setup needs attention; tell the owner, and change nothing "
              "without their yes:")
        for line in found:
            print(f"- {line}")


if __name__ == "__main__":
    main()
