import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HOOK = Path(__file__).with_name("setup_check.py").resolve()


class SetupCheckTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.skills = self.home / "skills"
        self.write("skills/fog/SKILL.md")
        self.write("skills/chevron/SKILL.md")
        self.write("skills/chevron/scripts/run.sh")
        for name in ("pi-jail", "vibe-jail", "claude-jail", "agy-jail", "jail_files.py", "vibe-budget"):
            self.write(f"skills/chevron/jail/{name}", name)
            self.write(f".local/bin/{name}", name)
        self.write("skills/chevron/jail/extensions/gate.ts", "gate")
        self.write(".pi/agent/extensions/gate.ts", "gate")
        self.write("skills/chevron/jail/protect/owner/repo", "src/guard.py  # why\ndocs/\n")
        self.write(".config/pi-jail/protect/owner/repo", "docs\nsrc/guard.py\n")
        self.links = self.home / ".claude/skills"
        self.links.mkdir(parents=True)
        for name in ("fog", "chevron"):
            (self.links / name).symlink_to(self.skills / name)
        self.set_run("~/skills/chevron/scripts/run.sh")

    def write(self, name, text="x"):
        path = self.home / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def set_run(self, script):
        self.write(".claude/settings.json", json.dumps({"permissions": {"allow": [f"Bash({script} *)"]}}))

    def check(self):
        result = subprocess.run([sys.executable, "-I", str(HOOK)], capture_output=True, text=True,
                                env=dict(os.environ, HOME=str(self.home), SKILLS_DIR=str(self.skills)))
        self.assertEqual((result.returncode, result.stderr), (0, ""))
        return result.stdout.splitlines()[1:]

    def only(self, text):
        found = self.check()
        self.assertEqual(len(found), 1, found)
        self.assertIn(text, found[0])

    def test_complete_setup_is_silent(self):
        self.assertEqual(self.check(), [])

    def test_unlinked_skill(self):
        (self.links / "fog").unlink()
        self.only("fog is not linked")

    def test_link_to_a_renamed_skill(self):
        (self.links / "old-name").symlink_to(self.skills / "old-name")
        self.only("old-name is a link to nothing")

    def test_broken_link_with_a_current_name_is_reported_once(self):
        (self.links / "fog").unlink()
        (self.links / "fog").symlink_to(self.home / "gone")
        self.only("fog is a link to nothing")

    def test_a_separate_copy_in_the_codex_folder(self):
        self.write(".agents/skills/fog/SKILL.md")
        (self.home / ".agents/skills/chevron").symlink_to(self.skills / "chevron")
        self.only(".agents/skills/fog is not this checkout's fog")

    def test_other_skills_are_ignored(self):
        self.write(".claude/skills/someone-elses/SKILL.md")
        self.assertEqual(self.check(), [])

    def test_old_jail_and_missing_extension(self):
        self.write(".local/bin/vibe-jail", "old")
        (self.home / ".pi/agent/extensions/gate.ts").unlink()
        found = "\n".join(self.check())
        self.assertIn("bin/vibe-jail is missing or differs", found)
        self.assertIn("extensions/gate.ts is missing or differs", found)

    def test_protect_list_may_add_but_not_lack_entries(self):
        self.write(".config/pi-jail/protect/owner/repo", "docs/\nsrc/guard.py\nextra/\n")
        self.assertEqual(self.check(), [])
        self.write(".config/pi-jail/protect/owner/repo", "docs/\n# src/guard.py\n")
        self.only("does not protect src/guard.py")
        (self.home / ".config/pi-jail/protect/owner/repo").unlink()
        self.only("does not protect docs, src/guard.py")

    def test_machine_without_jails_is_not_told_to_install_them(self):
        (self.home / ".local/bin/pi-jail").unlink()
        self.write(".local/bin/vibe-jail", "old")
        self.assertEqual(self.check(), [])

    def test_settings_naming_a_missing_script(self):
        for script in ("~/skills/old/run.sh", "$HOME/skills/old/run.sh", f"{self.home}/skills/old/run.sh",
                       f"{self.home}/elsewhere/skills/old/run.sh"):
            with self.subTest(script=script):
                self.set_run(script)
                self.only(f"names {script}, which does not exist")

    def test_nothing_is_changed(self):
        (self.links / "fog").unlink()
        self.write(".local/bin/pi-jail", "old")
        before = sorted((str(p), p.lstat().st_mtime_ns) for p in self.home.rglob("*"))
        self.assertEqual(len(self.check()), 2)
        self.assertEqual(sorted((str(p), p.lstat().st_mtime_ns) for p in self.home.rglob("*")), before)


if __name__ == "__main__":
    unittest.main()
