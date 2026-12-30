#!/usr/bin/env python3
"""Sync the private agent-memory repo at session start and end.

    memory_sync.py start   sync now; print only what Claude should know (SessionStart)
    memory_sync.py end     sync in a detached process, since SessionEnd gives hooks little time

One sync: commit local notes, rebase on the remote, push. Anything unpushed is scanned for secrets
first. A finding, a conflict or a network failure stops the sync and leaves every note on disk; the
next start tries again and says why it failed. It never force-pushes or resolves a conflict.

Start also fast-forwards the skills checkout this hook lives in, since every agent loads its skills
from there. It pulls only on master with no changed tracked files, and otherwise warns; it never
switches branch, merges or stashes. Last, it fetches the repo the session started in, without touching
its files, and warns when the current branch is behind its upstream. After the pull it runs
setup_check.py, which reports what this machine's own setup still lacks.
"""

import fcntl
import os
import re
import socket
import subprocess
import sys
from pathlib import Path

REPO = Path(os.environ.get("AGENT_MEMORY_DIR", Path.home() / "agent-memory"))
SKILLS = Path(os.environ.get("SKILLS_DIR", Path(__file__).resolve().parents[2]))
BRANCH = "master"
MAX_BYTES = 1_000_000
SECRET = re.compile("|".join([
    r"eyJ[\w-]{15,}\.[\w-]+",
    r"\bsk[-_][\w-]{16,}",
    r"gh[pousr]_\w{20,}",
    r"github_pat_\w{10,}",
    r"AKIA[A-Z0-9]{16}",
    r"-----BEGIN [A-Z ]*PRIVATE",
    r"tskey-[\w-]{8,}",
    r"xox[bap]-[\w-]{8,}",
    r"(?:password|passwd|secret|token|api[_-]?key|bearer)[\"' `]*[:=][ \"'`]*[\w+/.-]{10,}",
    r"://[^/\s:@]+:[^/\s@]+@",
]), re.I)


class Stop(Exception):
    """The sync cannot go on; the message is for Claude and the owner."""


def git(*args, check=True, timeout=20, repo=REPO):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_EDITOR="true", LC_ALL="C")
    for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"):
        env.pop(name, None)
    result = subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-C", str(repo), *args],
                            env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
                            errors="replace", timeout=timeout)
    if check and result.returncode:
        raise Stop(f"git {args[0]} failed")
    return result


def out(*args):
    return git(*args).stdout


def names(*args):
    return [name for name in out(*args).split("\0") if name]


def refuse_secrets(old, new):
    """Scan every added line. `new` is "" for the index. Never prints the secret itself."""
    target = ["--cached", old] if not new else [old, new]
    for name in names("diff", "--name-only", "--diff-filter=d", "-z", *target):
        if SECRET.search(name):
            raise Stop("a file name looks like a secret")
        if int(out("cat-file", "-s", f"{new}:{name}")) > MAX_BYTES:
            raise Stop(f"{name} is over {MAX_BYTES} bytes")
        diff = out("diff", "--text", "--no-ext-diff", "--no-textconv", "-U0", *target, "--", name)
        body = diff.partition("\n@@")[2]
        if any(line.startswith("+") and SECRET.search(line) for line in body.splitlines()):
            raise Stop(f"{name} may contain a secret")


def sync():
    """Return the names of files that changed because of the remote."""
    if out("branch", "--show-current").strip() != BRANCH or out("ls-files", "-u"):
        raise Stop(f"the repo is not cleanly on {BRANCH}")
    git("add", "-A")
    try:
        refuse_secrets("HEAD", "")
    except Exception:
        git("reset", "-q")
        raise
    if git("diff", "--cached", "--quiet", check=False).returncode:
        git("commit", "-q", "-m", f"Sync from {socket.gethostname()}")

    if git("fetch", "-q", "origin", BRANCH, check=False).returncode:
        raise Stop("GitHub could not be reached")
    remote = f"origin/{BRANCH}"
    incoming = names("diff", "--name-only", "-z", f"HEAD...{remote}")
    if int(out("rev-list", "--count", f"HEAD..{remote}")):
        if git("rebase", "-q", remote, check=False).returncode:
            git("rebase", "--abort", check=False)
            raise Stop("notes changed on two machines and conflict")
    # Commit by commit: a secret added and then removed would still be in the pushed history.
    for commit in out("rev-list", f"{remote}..HEAD").split():
        refuse_secrets(f"{commit}^", commit)
    if int(out("rev-list", "--count", f"{remote}..HEAD")):
        if git("push", "-q", "origin", f"HEAD:{BRANCH}", check=False).returncode:
            raise Stop("the push was refused")
    return incoming


def run():
    if not (REPO / ".git").is_dir():
        return
    with open(REPO / ".git" / "memory-sync.lock", "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return  # another session is already syncing
        try:
            incoming = sync()
        except Stop as stop:
            print(f"Shared memory did not sync: {stop}. Notes are safe in {REPO}; tell the owner.")
        except Exception as error:
            print(f"Shared memory did not sync ({type(error).__name__}). Notes are safe in {REPO}.")
        else:
            if incoming:
                more = f" and {len(incoming) - 5} more" if len(incoming) > 5 else ""
                print(f"Shared memory updated from another machine: {', '.join(incoming[:5])}{more}.")


def update_skills():
    if not (SKILLS / ".git").exists():
        return
    try:
        offline = git("fetch", "-q", "origin", BRANCH, check=False, timeout=10, repo=SKILLS).returncode
        branch = git("branch", "--show-current", repo=SKILLS).stdout.strip() or "a detached commit"
        behind = int(git("rev-list", "--count", f"HEAD..origin/{BRANCH}", repo=SKILLS).stdout)
        if behind and branch == BRANCH and not git(
                "status", "--porcelain", "--untracked-files=no", repo=SKILLS).stdout:
            if not git("merge", "-q", "--ff-only", f"origin/{BRANCH}", check=False,
                       repo=SKILLS).returncode:
                print(f"The skills checkout {SKILLS} was updated by {behind} commits.")
                return
    except Exception as error:
        print(f"The skills checkout {SKILLS} could not be checked ({type(error).__name__}).")
        return
    if branch != BRANCH or behind:
        note = " as of the last fetch" if offline else ""
        print(f"The skills checkout {SKILLS} is on {branch}, {behind} commits behind "
              f"origin/{BRANCH}{note}, so skills may be out of date; tell the owner.")


def check_setup():
    """Run the checkout's own copy in a new process, so a check that was just pulled is the one used."""
    script = SKILLS / "chief-of-staff" / "hooks" / "setup_check.py"
    if not script.is_file():
        return
    try:
        result = subprocess.run([sys.executable, "-I", str(script)], stdin=subprocess.DEVNULL,
                                capture_output=True, text=True, timeout=5)
        print(result.stdout, end="")
        failed = result.returncode
    except Exception:
        failed = True
    if failed:
        print(f"{script} failed, so this machine's skills setup was not checked.")


def fetch_session_repo():
    """Fetch the repo in the current folder, where the harness starts hooks."""
    here = Path.cwd()
    top = git("rev-parse", "--show-toplevel", check=False, repo=here).stdout.strip()
    if not top or Path(top).resolve() in (REPO.resolve(), SKILLS.resolve()):
        return  # no repo, or one already fetched above
    if git("remote", "get-url", "origin", check=False, repo=here).returncode:
        return
    try:
        offline = git("fetch", "-q", "--no-recurse-submodules", "origin", check=False, timeout=10,
                      repo=here).returncode
    except subprocess.TimeoutExpired:
        offline = True
    if offline:
        print(f"{top} could not be fetched, so its view of origin may be out of date.")
    behind = git("rev-list", "--count", "HEAD..@{upstream}", check=False, repo=here).stdout.strip()
    if behind not in ("", "0"):
        print(f"{top} is {behind} commits behind its upstream; pull before relying on its files.")


if __name__ == "__main__":
    if sys.argv[1:] == ["end"]:
        subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "sync"],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    elif sys.argv[1:] == ["start"]:
        run()
        update_skills()
        check_setup()
        fetch_session_repo()
    elif sys.argv[1:] == ["sync"]:  # the detached half of "end": nobody reads its output
        run()
    else:
        sys.exit(1)  # not 2: a hook must never block a session
