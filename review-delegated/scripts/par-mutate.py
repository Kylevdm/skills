#!/usr/bin/env python3
"""Break the code one rule at a time, in parallel copies, and name the test that catches each break.

    par-mutate.py <worktree> <pytest-binary> <breaks.tsv> <jobs> <testfile>...

breaks.tsv has one line per break, tab-separated: name, file, old text, new text ("\\n" for a newline).
The old text must occur exactly once in the file. Each job works in its own detached copy of the
worktree's HEAD, so the worktree itself is never edited. Jobs are capped at half the CPUs.
Every break runs every test file named, so name only the files that cover the changed code.

Exit 0: every break was caught. 1: a break survived, or a line could not be run. 2: nothing was run.
"""
import os
import pathlib
import queue
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

LIMIT = int(os.environ.get("PAR_MUTATE_TIMEOUT", "300"))  # seconds for one pytest run


def stop(message: str) -> None:
    print(f"par-mutate.py: {message}", file=sys.stderr)
    sys.exit(2)


def git(tree: str, *args: str) -> str:
    return subprocess.run(["git", "-C", tree, *args], check=True, capture_output=True, text=True).stdout


def run_tests(copy: str, pytest: str, tests: list[str]) -> tuple[int, str]:
    env = dict(os.environ, PYTHONPATH=copy, PYTHONDONTWRITEBYTECODE="1", TMPDIR="/tmp")
    try:
        done = subprocess.run([pytest, "-q", "-x", "--tb=no", "-rfE", "-p", "no:cacheprovider", *tests],
                              cwd=copy, env=env, capture_output=True, text=True, timeout=LIMIT)
    except subprocess.TimeoutExpired:
        return -1, f"no result in {LIMIT} s"
    lines = done.stdout.splitlines()
    named = [line.split(" - ")[0] for line in lines if line.startswith(("FAILED ", "ERROR "))]
    return done.returncode, (named or lines[-1:] or ["no output"])[0]


def try_break(line: str, copies: "queue.Queue[str]", pytest: str, tests: list[str]) -> tuple[str, str]:
    cells = line.split("\t")
    if len(cells) != 4:
        return line[:60], "NOT RUN: needs four tab-separated cells"
    name, file, old, new = (cell.replace("\\n", "\n") for cell in cells)
    copy = copies.get()
    try:
        path = pathlib.Path(copy, file)
        if not path.resolve().is_relative_to(pathlib.Path(copy).resolve()) or not path.is_file():
            return name, f"NOT RUN: no file {file}"
        text = path.read_text()
        if text.count(old) != 1 or old == new:
            return name, f"NOT RUN: old text found {text.count(old)} times" if old != new else "NOT RUN: no change"
        try:
            path.write_text(text.replace(old, new))
            code, detail = run_tests(copy, pytest, tests)
        finally:
            path.write_text(text)
    finally:
        copies.put(copy)
    if code == 0:
        return name, "SURVIVED"
    # pytest exits 1 for a failed test and 2 when a broken module stops collection.
    if code in (1, 2):
        return name, f"caught: {detail}"
    return name, f"NOT RUN: pytest exit {code}: {detail}"


def main() -> int:
    if len(sys.argv) < 6 or not sys.argv[4].isdigit() or int(sys.argv[4]) < 1:
        stop("usage: par-mutate.py <worktree> <pytest-binary> <breaks.tsv> <jobs> <testfile>...")
    tree, pytest, breaks, tests = sys.argv[1], os.path.abspath(sys.argv[2]), sys.argv[3], sys.argv[5:]
    lines = [line for line in pathlib.Path(breaks).read_text().splitlines() if line.strip()]
    if not lines:
        stop(f"{breaks} has no breaks")
    if git(tree, "status", "--porcelain").strip():
        stop(f"{tree} has uncommitted changes, which the copies would not have")
    jobs = min(int(sys.argv[4]), max(1, (os.cpu_count() or 2) // 2), len(lines))
    copies: queue.Queue[str] = queue.Queue()
    made: list[str] = []
    with tempfile.TemporaryDirectory(prefix="mut", dir="/tmp") as out:  # short: long paths break Unix sockets
        try:
            for i in range(jobs):
                made.append(f"{out}/{i}")
                git(tree, "worktree", "add", "-q", "--detach", made[-1], "HEAD")
                copies.put(made[-1])
            code, detail = run_tests(made[0], pytest, tests)
            if code != 0:
                stop(f"the tests must pass before anything is broken; pytest exit {code}: {detail}")
            with ThreadPoolExecutor(jobs) as pool:
                results = list(pool.map(lambda line: try_break(line, copies, pytest, tests), lines))
        finally:
            for copy in made:
                subprocess.run(["git", "-C", tree, "worktree", "remove", "--force", copy], capture_output=True)
    for name, result in results:
        print(f"{name}\t{result}")
    survived = sum(result == "SURVIVED" for _, result in results)
    not_run = sum(result.startswith("NOT RUN") for _, result in results)
    print(f"{len(results)} breaks: {len(results) - survived - not_run} caught, {survived} survived, {not_run} not run")
    return 1 if survived or not_run else 0


if __name__ == "__main__":
    sys.exit(main())
