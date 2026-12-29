import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from comments_hook import objection

IDENTITY = ["-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false"]


class PullRequestHook(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.repository = self.root / "app"
        self.repository.mkdir()
        self.git("init", "-q", "-b", "main")
        self.git("remote", "add", "origin", "git@github.com:someone/app.git")
        self.commit({"a.swift": "let a = 1\n"})
        self.git("checkout", "-q", "-b", "old")
        self.commit({"b.swift": "// b\n"})
        self.git("checkout", "-q", "main")
        self.commit({"Scripts/comments-baseline.json": "{}\n"})
        self.git("checkout", "-q", "-b", "commented")
        self.commit({"été.swift": "// c\nlet c = 1\n", "d.sh": "echo d\n"})
        self.git("checkout", "-q", "main")

    def git(self, *arguments):
        subprocess.run(["git", "-C", str(self.repository), *IDENTITY, *arguments], check=True, capture_output=True)

    def commit(self, files):
        for name, text in files.items():
            path = self.repository / name
            path.parent.mkdir(exist_ok=True)
            path.write_text(text, encoding="utf-8")
        self.git("add", "-A")
        self.git("commit", "-qm", "change")

    def tool(self, **values):
        call = {"tool_name": "mcp__t3-code__pull_request_create", "tool_input": values, "cwd": str(self.repository)}
        return objection(call)

    def shell(self, command, cwd=None):
        return objection({"tool_name": "Bash", "tool_input": {"command": command}, "cwd": str(cwd or self.repository)})

    def test_names_the_comment_and_the_skill(self):
        reason = self.tool(head="commented")
        self.assertIn("/delete-comment", reason)
        self.assertIn("été.swift:1:", reason)
        self.assertNotIn("d.sh", reason)

    def test_says_which_commit_it_read_and_when_to_stop(self):
        commit = subprocess.run(
            ["git", "-C", str(self.repository), "rev-parse", "commented"], check=True, capture_output=True, text=True
        ).stdout
        reason = self.tool(head="commented")
        self.assertIn(f"commented at {commit[:7]}", reason)
        self.assertIn("Don't sweep again.", reason)

    def test_a_clean_branch_passes(self):
        self.assertIsNone(self.tool(head="main"))
        self.assertIsNone(self.tool())

    def test_without_a_head_the_current_branch_counts(self):
        self.git("checkout", "-q", "commented")
        self.assertIsNotNone(self.tool())
        self.assertIsNotNone(self.shell("gh pr create --fill"))

    def test_only_what_is_committed_counts(self):
        (self.repository / "a.swift").write_text("// not committed\n", encoding="utf-8")
        self.assertIsNone(self.tool())

    def test_shell_options(self):
        for command in [
            "gh pr create --head commented --fill",
            "gh pr create -H someone:commented",
            "git push && gh pr new --head=\"commented\"",
            "gh pr create -R someone/app -H commented",
        ]:
            self.assertIsNotNone(self.shell(command), command)
        for command in ["gh pr list --head commented", "git commit -m create", "gh pr create -R other/tool -H commented"]:
            self.assertIsNone(self.shell(command), command)

    def test_shell_directory(self):
        self.git("checkout", "-q", "commented")
        self.assertIsNotNone(self.shell(f"cd \"{self.repository}\" && gh pr create", cwd=self.root))
        self.assertIsNotNone(self.shell("cd app; gh pr create", cwd=self.root))
        self.assertIsNone(self.shell("cd \"$UNKNOWN_FOLDER/app\" && gh pr create", cwd=self.root))

    def test_what_it_cannot_check_passes(self):
        self.assertIsNone(self.tool(head="old"))
        self.assertIsNone(self.tool(head="missing"))
        self.assertIsNone(self.tool(head="commented", repo="tool"))
        self.assertIsNone(self.shell("gh pr create", cwd=self.root))

    def test_a_long_list_is_cut(self):
        self.git("checkout", "-q", "commented")
        self.commit({"many.swift": "// x\nlet y = 1\n" * 30})
        self.assertTrue(self.tool().endswith("and 11 more"))


if __name__ == "__main__":
    unittest.main()
