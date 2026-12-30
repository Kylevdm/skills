import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HOOK = Path(__file__).with_name("memory_sync.py").resolve()
FAKE = "gh" + "p_" + "a1" * 15


def git(where, *args, check=True):
    return subprocess.run(["git", "-C", str(where), *args], check=check, capture_output=True,
                          text=True).stdout


class MemorySyncTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        git(self.root, "init", "-q", "--bare", "-b", "master", "remote.git")
        self.a = self.clone("a")
        (self.a / "base.md").write_text("one\n")
        git(self.a, "add", "-A")
        git(self.a, "commit", "-q", "-m", "base")
        git(self.a, "push", "-q", "origin", "HEAD:master")
        self.b = self.clone("b")

    def clone(self, name):
        git(self.root, "clone", "-q", "remote.git", name)
        path = self.root / name
        git(path, "config", "user.name", "Test")
        git(path, "config", "user.email", "test@example.invalid")
        if not git(path, "branch", "--show-current").strip() == "master":
            git(path, "checkout", "-q", "-b", "master")
        return path

    def sync(self, where, mode="start", skills="nowhere", cwd=None):
        result = subprocess.run([sys.executable, str(HOOK), mode], capture_output=True, text=True,
                                env=dict(os.environ, AGENT_MEMORY_DIR=str(where),
                                         SKILLS_DIR=str(self.root / skills)),
                                cwd=cwd or self.root, timeout=60)
        self.assertEqual((result.returncode, result.stderr), (0, ""))
        return result.stdout

    def remote(self, spec="master"):
        return git(self.root / "remote.git", "log", "-p", spec)

    def test_round_trip_is_silent_until_something_arrives(self):
        self.assertEqual(self.sync(self.a), "")
        (self.a / "note.md").write_text("hello\n")
        self.assertEqual(self.sync(self.a), "")
        self.assertIn("note.md", self.sync(self.b))
        self.assertEqual((self.b / "note.md").read_text(), "hello\n")
        self.assertEqual(self.sync(self.b), "")

    def test_both_sides_changed_different_files(self):
        (self.a / "a.md").write_text("a\n")
        self.sync(self.a)
        (self.b / "b.md").write_text("b\n")
        self.sync(self.b)
        self.sync(self.a)
        self.assertTrue((self.a / "b.md").exists() and (self.b / "a.md").exists())

    def test_deletion_syncs(self):
        (self.a / "base.md").unlink()
        self.sync(self.a)
        self.sync(self.b)
        self.assertFalse((self.b / "base.md").exists())

    def test_conflict_stops_and_keeps_both_versions(self):
        (self.a / "base.md").write_text("from a\n")
        self.sync(self.a)
        (self.b / "base.md").write_text("from b\n")
        self.assertIn("conflict", self.sync(self.b))
        self.assertEqual((self.b / "base.md").read_text(), "from b\n")
        self.assertIn("from a", self.remote())
        self.assertNotIn("from b", self.remote())
        self.assertFalse((self.b / ".git" / "rebase-merge").exists())
        self.assertIn("conflict", self.sync(self.b))

    def test_secret_is_never_committed_or_shown(self):
        (self.a / "note.md").write_text(f"key {FAKE}\n")
        message = self.sync(self.a)
        self.assertIn("may contain a secret", message)
        self.assertNotIn(FAKE, message)
        self.assertNotIn(FAKE, git(self.a, "log", "-p"))
        self.assertTrue((self.a / "note.md").exists())
        (self.a / "note.md").write_text("clean\n")
        self.assertEqual(self.sync(self.a), "")
        self.assertIn("clean", self.remote())

    def test_secret_shapes(self):
        for text in (f"++ {FAKE}", "api_key: abcdefghijkl", "sk_live_" + "a" * 20,
                     "eyJhbGciOiJIUzI1NiJ9abc.def", "https://user:pa55@host/x",
                     "-----BEGIN RSA PRIVATE KEY-----", "x\0" + FAKE):
            with self.subTest(text=text):
                (self.a / "note.md").write_text(text + "\n")
                self.assertIn("may contain a secret", self.sync(self.a))

    def test_secret_in_hand_made_history_is_not_pushed(self):
        (self.a / "note.md").write_text(FAKE + "\n")
        git(self.a, "add", "-A")
        git(self.a, "commit", "-q", "-m", "leak")
        (self.a / "note.md").write_text("removed\n")
        self.assertIn("may contain a secret", self.sync(self.a))
        self.assertNotIn(FAKE, self.remote())

    def test_odd_names_and_large_files(self):
        (self.a / 'sp ace "é.md').write_text("fine\n")
        self.assertEqual(self.sync(self.a), "")
        (self.a / "big.md").write_text("x" * 1_000_001)
        self.assertIn("over", self.sync(self.a))

    def test_offline_keeps_the_commit_for_next_time(self):
        os.rename(self.root / "remote.git", self.root / "gone.git")
        (self.a / "note.md").write_text("later\n")
        self.assertIn("could not be reached", self.sync(self.a))
        os.rename(self.root / "gone.git", self.root / "remote.git")
        self.assertEqual(self.sync(self.a), "")
        self.assertIn("later", self.remote())

    def test_other_branch_and_missing_repo(self):
        git(self.a, "checkout", "-q", "-b", "side")
        (self.a / "note.md").write_text("x\n")
        self.assertIn("not cleanly on master", self.sync(self.a))
        self.assertEqual(self.sync(self.root / "nowhere"), "")

    def test_end_returns_at_once_and_still_syncs(self):
        (self.a / "note.md").write_text("bye\n")
        start = time.monotonic()
        self.assertEqual(self.sync(self.a, "end"), "")
        self.assertLess(time.monotonic() - start, 1)
        for _ in range(100):
            if "bye" in self.remote():
                return
            time.sleep(0.1)
        self.fail("detached sync never pushed")

    def test_repo_git_hooks_do_not_run(self):
        hook = self.a / ".git" / "hooks" / "pre-commit"
        hook.write_text("#!/bin/sh\ntouch ran\n")
        hook.chmod(0o755)
        (self.a / "note.md").write_text("x\n")
        self.sync(self.a)
        self.assertFalse((self.a / "ran").exists())

    def push_from_a(self, name):
        (self.a / name).write_text("new\n")
        self.sync(self.a)

    def test_clean_skills_checkout_is_fast_forwarded(self):
        skills = self.clone("skills")
        (skills / "untracked").write_text("mine\n")
        self.push_from_a("new.md")
        self.assertIn("updated by 1 commits", self.sync(self.a, skills="skills"))
        self.assertTrue((skills / "new.md").exists() and (skills / "untracked").exists())
        self.assertEqual(self.sync(self.a, skills="skills"), "")

    def test_skills_checkout_with_own_commits_is_not_merged(self):
        skills = self.clone("skills")
        (skills / "own.md").write_text("own\n")
        git(skills, "add", "-A")
        git(skills, "commit", "-q", "-m", "own")
        head = git(skills, "rev-parse", "HEAD")
        self.push_from_a("new.md")
        self.assertIn("1 commits behind", self.sync(self.a, skills="skills"))
        self.assertEqual(git(skills, "rev-parse", "HEAD"), head)

    def test_session_repo_is_fetched_and_left_alone(self):
        self.push_from_a("new.md")
        message = self.sync(self.a, cwd=self.b)
        self.assertIn("is 1 commits behind its upstream", message)
        self.assertFalse((self.b / "new.md").exists())
        self.assertIn("new.md", git(self.b, "ls-tree", "--name-only", "origin/master"))
        git(self.b, "merge", "-q", "--ff-only", "origin/master")
        self.assertEqual(self.sync(self.a, cwd=self.b), "")
        os.rename(self.root / "remote.git", self.root / "gone.git")
        self.assertIn("could not be fetched", self.sync(self.root / "nowhere", cwd=self.b))

    def test_setup_check_is_the_one_just_pulled(self):
        skills = self.clone("skills")
        hooks = self.a / "chief-of-staff" / "hooks"
        hooks.mkdir(parents=True)
        (hooks / "setup_check.py").write_text("print('- needs a link')\n")
        self.sync(self.a)
        message = self.sync(self.a, skills="skills")
        self.assertIn("updated by 1 commits", message)
        self.assertIn("- needs a link", message)
        (skills / "chief-of-staff/hooks/setup_check.py").write_text("raise SystemExit(1)\n")
        self.assertIn("setup was not checked", self.sync(self.a, skills="skills"))

    def test_session_repo_without_origin_is_silent(self):
        git(self.root, "init", "-q", "local")
        self.assertEqual(self.sync(self.a, cwd=self.root / "local"), "")

    def test_stale_skills_checkout_is_reported_and_left_alone(self):
        skills = self.clone("skills")
        self.assertEqual(self.sync(self.a, skills="skills"), "")
        git(skills, "checkout", "-q", "-b", "side")
        self.assertIn("is on side, 0 commits behind", self.sync(self.a, skills="skills"))
        git(skills, "checkout", "-q", "master")
        (skills / "base.md").write_text("edited\n")
        self.push_from_a("new.md")
        self.assertIn("is on master, 1 commits behind", self.sync(self.a, skills="skills"))
        self.assertFalse((skills / "new.md").exists())
        os.rename(self.root / "remote.git", self.root / "gone.git")
        self.assertIn("as of the last fetch", self.sync(self.root / "nowhere", skills="skills"))


if __name__ == "__main__":
    unittest.main()
