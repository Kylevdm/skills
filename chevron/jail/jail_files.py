"""What all four jails share: which worktree they take, the repo's protect list, and what of the machine a run can see.

Installed beside the jails (install.sh) and mounted beside them inside; it runs nothing by itself.

- Protect list: ~/.config/pi-jail/protect/<owner>/<repo>, in lower case, named after the GitHub address of `origin` in the repo's own
  git config. So a moved, renamed or fresh checkout finds the same list, and a run can't change which one, as that config is read-only there.
  One path per line, a "/" at the end for a folder, "#" for comments. A repo with nothing to protect needs a list that says `none`.
  The list must be a plain file with one name, reached through no symlink below the home folder, or a run could have a way to write to it.
- The machine: an empty root with /usr and the files of /etc named in ETC, read-only. Each jail adds its tools, the worktree and the git directory.
"""
import glob, os, re, stat, subprocess
HOME = os.path.expanduser("~")
LISTS = f"{HOME}/.config/pi-jail/protect"
ORIGIN = re.compile(r"(?:https://(?:[a-z0-9._~%!$&'()*+,;=:-]*@)?github\.com/|git@github\.com:|ssh://git@github\.com/)([a-z0-9][a-z0-9-]*)/([a-z0-9._-]+?)(?:\.git)?/?", re.I | re.A)
# Accounts and name lookup, libraries, certificates (not the private keys beside them), fonts, time zone, and what /usr links into.
ETC = ("passwd", "group", "nsswitch.conf", "hosts", "services", "protocols", "ld.so.cache", "ld.so.conf", "ld.so.conf.d", "alternatives",
       "ssl/certs", "ssl/openssl.cnf", "ca-certificates", "fonts", "localtime", "timezone", "mime.types", "os-release", "python3*")


class Refused(Exception): pass


def git(*args):
    """Run git without the caller's GIT_* variables, which can point it at another repo or config."""
    return subprocess.run(["git", *args], capture_output=True, text=True, env={k: v for k, v in os.environ.items() if not k.startswith("GIT_")})


def git_dir(path):
    """The git directory that a checkout shares with its repo's other worktrees, or Refused if that repo doesn't know this checkout."""
    p = git("-C", path, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-dir", "--git-common-dir")
    got = p.stdout.split("\n")[:-1]
    if p.returncode or len(got) != 3: raise Refused(f"{path} is not a git checkout")
    top, own, common = got; dot = os.path.realpath(f"{top}/.git")
    if dot == os.path.realpath(common): return common  # the main checkout
    # A .git file only names a git directory, and can be a copy of another repo's. The admin folder it names must name it back.
    try: back = open(f"{own}/gitdir").read().rstrip("\n")
    except (OSError, ValueError): back = None
    if not back or os.path.realpath(os.path.join(own, back)) != dot:
        raise Refused(f"{top} is not a worktree that {common} knows (if it was moved: git worktree repair)")
    return common


def worktree(path):
    """(worktree, git directory, main checkout), or Refused unless it is a linked worktree that is safe to make writable."""
    wt = os.path.realpath(path)
    if os.path.islink(f"{wt}/.git") or not os.path.isfile(f"{wt}/.git"): raise Refused(f"{wt} is not a linked git worktree (git worktree add)")
    common = git_dir(wt); repo = os.path.dirname(common)
    if wt in (repo, HOME, "/") or wt.startswith(HOME + "/."): raise Refused(f"unsafe worktree {wt}")
    if f"{os.path.realpath(common)}/".startswith(f"{wt}/"): raise Refused(f"the git directory of {wt} is inside it")
    if f"{wt}/".startswith(f"{os.path.realpath(common)}/"): raise Refused(f"{wt} is inside the git directory")
    return wt, common, repo


def policy(common):
    """(the list's path, its entries; no entries if it says `none`), or Refused."""
    p = git("config", "--file", f"{common}/config", "--no-includes", "--get-all", "remote.origin.url")
    urls = p.stdout.splitlines()
    if len(urls) != 1: raise Refused(f"can't tell which protect list applies: {common}/config has {len(urls) or 'no'} addresses for origin, not one")
    m = ORIGIN.fullmatch(urls[0])
    if not m or m[2] in (".", ".."): raise Refused(f"can't tell which protect list applies: origin in {common}/config is not a GitHub repo")
    lst = f"{LISTS}/{m[1].lower()}/{m[2].lower()}"
    try:
        at = os.lstat(lst)
        if os.path.realpath(lst) != os.path.realpath(HOME) + lst[len(HOME):]: raise Refused(f"{lst} is, or is reached through, a symlink; put the list itself there")
        if stat.S_ISREG(at.st_mode) and at.st_nlink != 1: raise Refused(f"{lst} has a second name (a hard link); put a copy there")
        lines = open(lst, encoding="utf-8").read().split("\n")  # not splitlines, which also splits at characters a file name can have
    except (OSError, ValueError) as e:
        if isinstance(e, FileNotFoundError):
            raise Refused(f"no protect list for this repo. Agree with the user what runs must not change, then write {lst}: one path per line, or just `none`") from None
        raise Refused(f"can't read {lst} ({type(e).__name__})") from None
    listed = [p for line in lines if (p := line.split("#")[0].strip(" \t"))]
    if not listed: raise Refused(f"{lst} is empty; if nothing needs protecting, it must say `none`")
    if listed == ["none"]: return lst, []
    if "none" in listed: raise Refused(f"{lst} says `none` and also lists paths")
    if bad := [p for p in listed if not p.isprintable() or {"", ".", ".."} & set(p.rstrip("/").split("/"))]: raise Refused(f"bad path in {lst}: {ascii(bad[0])[1:-1]}")
    return lst, listed


def view(jail, inside):
    """bwrap's mounts for an otherwise empty machine, with the jail's own program at `inside`. End the mounts with SEAL."""
    a = ["--tmpfs", "/", "--ro-bind", "/usr", "/usr"]
    for d in ("/bin", "/sbin", "/lib", "/lib32", "/lib64", "/libx32"):
        if os.path.islink(d): a += ["--symlink", os.readlink(d), d]
        elif os.path.isdir(d): a += ["--ro-bind", d, d]
    for f in (f for name in ETC for f in sorted(glob.glob(f"/etc/{name}"))): a += ["--ro-bind", f, f]
    a += ["--dev", "/dev", "--proc", "/proc"]
    for t in ("/tmp", "/var/tmp", "/run", "/home", HOME): a += ["--tmpfs", t]
    return a + ["--ro-bind", os.path.realpath(jail), inside, "--ro-bind", os.path.realpath(__file__), f"{os.path.dirname(inside)}/jail_files.py"]


SEAL = ["--remount-ro", "/"]  # last, since a mount may still need a folder made in the root


def worktree_mounts(wt, listed):
    """Read-only (listed, from policy) and hidden paths in the worktree. An earlier run could have left a symlink there, and bwrap can follow one out of
    the jail while it sets up a mount (CVE-2026-87766), so every mount point must be free of them."""
    def at(p):
        """p itself, if it can be protected at this one name."""
        try: real = os.path.realpath(p, strict=True)
        except OSError: real = None
        if real != p: raise Refused(f"{os.path.relpath(p, wt)} is, or is reached through, a symlink; the jail can't protect it")
        if not os.path.isdir(p) and os.lstat(p).st_nlink != 1: raise Refused(f"{os.path.relpath(p, wt)} has a second name (a hard link); the jail can't protect it")
        return p
    def there(p):
        try: os.lstat(f"{wt}/{p}"); return True
        except (FileNotFoundError, NotADirectoryError): return False
        except OSError as e: raise Refused(f"can't look at the protected path {p} ({e.strerror})") from None
    a = ["--ro-bind", at(f"{wt}/.git"), f"{wt}/.git"]
    prots = [p.rstrip("/") for p in listed]
    prots = [p for p in prots if there(p)]
    # Every folder above a protected path becomes a mount too, so the jail can't rename it and put another in its place.
    above = {"/".join(p.split("/")[:n]) for p in prots for n in range(1, p.count("/") + 1)}
    for d in sorted(above, key=lambda d: d.count("/")): a += ["--bind", at(f"{wt}/{d}"), f"{wt}/{d}"]
    for p in prots: a += ["--ro-bind", at(f"{wt}/{p}"), f"{wt}/{p}"]
    def unreadable(e): raise Refused(f"can't search {e.filename}")
    for p in prots:  # a file in a protected folder must have no second name either
        for d, _, files in os.walk(f"{wt}/{p}", onerror=unreadable) if os.path.isdir(f"{wt}/{p}") else ():
            for f in files:
                if not os.path.islink(f"{d}/{f}"): at(f"{d}/{f}")
    hidden = 0
    for d, dirs, files in os.walk(wt, onerror=unreadable):  # doesn't follow symlinks
        dirs[:] = [x for x in dirs if x != "node_modules"]
        for f in files + dirs:
            if not f.startswith(".env") or f.endswith(".example"): continue
            if os.path.islink(f"{d}/{f}"):  # inside the worktree, it gives a secret a second name; outside, the jail shows the target by its own name or not at all
                if os.path.exists(f"{d}/{f}") and os.path.realpath(f"{d}/{f}").startswith(f"{wt}/"): raise Refused(f"{os.path.relpath(f'{d}/{f}', wt)} is a symlink to a file the jail would show")
            elif f in files:
                hidden += 1
                if hidden > 1000: raise Refused("more than 1000 .env files to hide")
                a += ["--ro-bind", "/dev/null", at(f"{d}/{f}")]
    return a
