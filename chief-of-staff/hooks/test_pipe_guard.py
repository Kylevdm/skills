import json
from pathlib import Path
import subprocess
import unittest


HOOK = Path(__file__).with_name('pipe_guard.py').resolve()


class PipeGuardTest(unittest.TestCase):
    def run_hook(self, payload, timeout=5):
        return subprocess.run([str(HOOK)], input=payload, text=True,
                              capture_output=True, timeout=timeout, check=False)

    def check_commands(self, commands, code):
        for command, name in commands:
            with self.subTest(command=command):
                payload = json.dumps({'tool_name': 'Bash', 'tool_input': {'command': command}})
                result = self.run_hook(payload)
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertEqual(result.stdout, '')
                self.assertEqual(result.stderr, '' if code == 0 else
                                 f'{name} can fail unnoticed in a pipeline; put set -o pipefail; first.\n')

    def test_denied_pipelines(self):
        self.check_commands([
            ('pytest -q 2>&1 | tail -1 && git push', 'pytest'),
            ('ruff check . | head; mypy x', 'ruff'),
            ('FOO=1 timeout 600 .venv/bin/python -m pytest | tee log', 'python -m pytest'),
            ('bash ~/Development/skills/pi-delegate/scripts/run.sh a b c | tee log', 'run.sh'),
            ('cd x && (pytest | tail)', 'pytest'),
            ('set -o pipefail; set +o pipefail; pytest | tail', 'pytest'),
            ('pytest |& tail', 'pytest'),
            ('pytest |\n tail', 'pytest'),
            ("cat <<'E'\nset -o pipefail\nE\npytest | tail", 'pytest'),
            ('echo x |\n # continue\n pytest | head', 'pytest'),
            ('pyte\\\nst \\\n | tail', 'pytest'),
            ('true & pytest | cat', 'pytest'),
            ('false || mypy | tail', 'mypy'),
            ('pytest >| f | tail', 'pytest'),
            ('>f 2>&1 pytest | head', 'pytest'),
            ('cat <<-X\n\tset -o pipefail; echo "$PIPESTATUS"\n\tX\npytest | head', 'pytest'),
            ("pytest | cat; echo '$PIPESTATUS' # ${PIPESTATUS[0]}", 'pytest'),
            (r'pytest | cat; echo "\$PIPESTATUS" "$PIPESTATUS_OTHER"', 'pytest'),
            ('pytest | tail; set -o pipefail', 'pytest'),
        ], 2)

    def test_guarded_command_positions(self):
        self.check_commands([
            ('.venv/bin/pytest | cat', 'pytest'),
            ('".venv/bin/mypy" | cat', 'mypy'),
            ('./bump-version.sh | cat', 'bump-version.sh'),
            ('../pi-delegate/scripts/run.sh | cat', 'run.sh'),
            ('sh -x ./bump-version.sh | cat', 'bump-version.sh'),
            ('bash -- .venv/bin/pytest | cat', 'pytest'),
            ('python3 -m mypy | cat', 'python -m mypy'),
            ('python3.11 -I -X dev -m ruff | cat', 'python -m ruff'),
            ('python -m unittest | cat', 'python -m unittest'),
            ('env -i -u HOME A="x y" timeout --signal TERM -k 5s 2m pytest | cat', 'pytest'),
            ('time -p nice -n 4 nohup uv run --project here -- pytest | cat', 'pytest'),
            ('(pytest) | tail', 'pytest'),
            ('{ ! pytest; } | cat', 'pytest'),
            ('if pytest | tail; then :; fi', 'pytest'),
            ('if true; then pytest | tail; else :; fi', 'pytest'),
            ('if false; then :; else pytest | tail; fi', 'pytest'),
            ('while pytest | tail; do break; done', 'pytest'),
            ('until true; do pytest | tail; done', 'pytest'),
        ], 2)

    def test_allowed_pipelines_and_text(self):
        self.check_commands([(command, '') for command in [
            'grep pytest f | head',
            'echo "pytest | tail"',
            'git log | grep mypy',
            'cat f | pytest',
            'pytest || true',
            'which pytest | cat',
            'git commit -m "run pytest | tail"',
            'echo x |\n pytest 2>&1 >| log',
            'pytest >| log 2>&1',
            'cat f | (pytest)',
            'echo | { pytest; }',
            'pytest; echo x | head',
            'pytest && echo x | head',
            'pytest & echo x | head',
            'pytest\necho x | head',
            'pytest # | tail',
            'echo x#y | head',
            'cat <<X\npytest | tail\nX\necho x | head',
            'cat <<X\ncontinued\\\nX\npytest | tail\nX',
            'cat <<X <<-"Y" |\npytest | tail\nX\n\tpytest | tail\n\tY\nhead',
            'cat <<< "pytest | tail"',
            'echo "$(pytest | tail)" | cat',
            'echo `pytest | tail` | cat',
            'bash -c "pytest | tail" | cat',
            'python -c "pass" -m pytest | cat',
            'python test.py -m pytest | cat',
            'python - -m pytest | cat',
            './scripts/run.sh | cat',
            'set -o pipefail; pytest | tail',
            'set -uo pipefail\npytest | tail',
            'set -u -o pipefail; pytest | tail',
            'set -o pipefail && mypy | cat',
            'pytest | cat; echo $PIPESTATUS',
            'pytest | cat; code=${PIPESTATUS[0]}',
            'pytest | cat; echo "${PIPESTATUS[@]}"',
            "pytest | cat; echo 'reserved'\"${PIPESTATUS[0]}\"",
        ]], 0)

    def test_denied_errexit(self):
        for command in ['set -e; make; git push',
                        'set -euo pipefail\npytest | tail',
                        'set -e -o pipefail; pytest | tail',
                        'set -o errexit; make',
                        'cd x && set -eu && make',
                        '(set -e; make; git push)',
                        'if true; then set -e; fi; make']:
            with self.subTest(command=command):
                result = self.run_hook(json.dumps({'tool_name': 'Bash', 'tool_input': {'command': command}}))
                self.assertEqual((result.returncode, result.stdout), (2, ''))
                self.assertTrue(result.stderr.startswith('set -e is ignored here'), result.stderr)

    def test_reports_both_problems(self):
        result = self.run_hook(json.dumps({'tool_name': 'Bash',
                                           'tool_input': {'command': 'set -e; pytest | tail'}}))
        self.assertEqual(result.returncode, 2)
        self.assertEqual([line.split()[0] for line in result.stderr.splitlines()], ['pytest', 'set'])

    def test_allowed_errexit(self):
        self.check_commands([(command, '') for command in [
            "bash -e -o pipefail <<'X'\nmake\ngit push\nX",
            "bash <<'X'\nset -e\nmake\nX",
            "cat > run.sh <<'X'\nset -euo pipefail\nX",
            "bash -c 'set -e; make'",
            "ssh host 'set -e; make'",
            'git commit -m "explain set -e"',
            'grep -n "set -e" run.sh',
            'echo set -e',
            'set +e; make',
            'set -- -e; make',
            'set -x; make',
        ]], 0)

    def test_fail_open(self):
        for payload in ('{', 'null', '[]', '{}',
                        '{"tool_name":"Read","tool_input":{"command":"pytest | cat"}}',
                        '{"tool_name":"Bash","tool_input":{"command":false}}',
                        '{"tool_name":"Bash","tool_input":null}'):
            with self.subTest(payload=payload):
                result = self.run_hook(payload)
                self.assertEqual((result.returncode, result.stdout, result.stderr), (0, '', ''))
        self.check_commands([(command, '') for command in
                             ("pytest | tail; echo '", 'pytest | tail; echo "',
                              'pytest | tail; echo $(echo unterminated')], 0)

    def test_large_input_finishes_within_two_seconds(self):
        # Many tokens, not just one long quoted string that the scanner can skip.
        command = 'echo ' + 'arg ' * 262144 + '| pytest'
        result = self.run_hook(json.dumps({'tool_name': 'Bash', 'tool_input': {'command': command}}),
                               timeout=2)
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, '', ''))


if __name__ == '__main__':
    unittest.main()
