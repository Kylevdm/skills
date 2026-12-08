#!/usr/bin/env python3
"""Catch shell pipelines that can mask a failed check or skill run.

This is a quality check, not a shell interpreter. Command substitutions and
bash -c strings are not inspected for commands; set state is tracked lexically.
"""

import json
import re
import sys


OP = re.compile(r'[0-9]*(?:<<<|<<-|<<|>>|>\||[<>]&|<>|[<>])|&>>?|\|[|&]?|&&?|[;()\n]')
BARE = re.compile(r'''[^ \t\n;&|()<>'"\\$`]+''')
DOUBLE = re.compile(r'[^"\\$`]+')
STATUS = re.compile(r'\$(?:\{[!#]?)?PIPESTATUS(?![a-zA-Z0-9_])')
ASSIGN = re.compile(r'[a-zA-Z_][a-zA-Z0-9_]*=')
PYTHON = re.compile(r'python(?:3(?:\.[0-9]+)?)?')
CHECKS = {'pytest', 'mypy', 'ruff'}
SCRIPTS = CHECKS | {'bump-version.sh'}
MODULES = CHECKS | {'unittest'}
CLOSERS = {'{': '}', 'if': 'fi', 'while': 'done', 'until': 'done'}
WRAPPERS = {
    'env': {'-u', '-C', '--unset', '--chdir', '-S', '--split-string'},
    'timeout': {'-k', '-s', '--kill-after', '--signal'},
    'nice': {'-n', '--adjustment'}, 'nohup': set(), 'time': {'-f', '-o'},
    'uv': {'--project', '--directory', '--python', '-p', '--with', '--group',
           '--with-editable', '--with-requirements', '--env-file', '--extra'},
}


def check(text):
    i, reads_status = 0, False

    def word(delimiter=False):
        nonlocal i, reads_status
        parts, double, literal = [], False, False
        while i < len(text):
            c = text[i]
            if m := (DOUBLE if double else BARE).match(text, i):
                parts.append(m[0])
                i = m.end()
                continue
            start = i
            i += 1
            if c == '"':
                double, literal = not double, True
            elif c == "'" and not double:
                end = text.index("'", i)
                parts.append(text[i:end])
                i, literal = end + 1, True
            elif c == '\\':
                following = text[i]
                if not double or following in '"\\$`\n':
                    i += 1
                    if following != '\n':
                        parts.append(following)
                        literal = True
                else:
                    parts.append(c)
            elif c == '`' or (c == '$' and text.startswith('(', i)):
                if c == '`':
                    while text[i] != '`':
                        i += 2 if text[i] == '\\' else 1
                    i += 1
                else:
                    i += 1
                    previous_status = reads_status
                    for _ in scan(nested=True):
                        pass
                    if delimiter:
                        reads_status = previous_status
                parts.append(text[start:i] if delimiter else '\0')
            elif c == '$':
                reads_status |= not delimiter and STATUS.match(text, start) is not None
                parts.append(c)
            else:
                i = start
                break
        if double:
            raise ValueError('unclosed quote')
        return ('literal' if literal else 'word'), ''.join(parts)

    def scan(nested=False):
        nonlocal i
        depth, redirect, docs = 0, '', []
        while i < len(text):
            if text[i] in ' \t':
                i += 1
            elif text.startswith('\\\n', i):
                i += 2
            elif text[i] == '#':
                end = text.find('\n', i)
                i = len(text) if end < 0 else end
            elif m := OP.match(text, i):
                op = m[0].lstrip('0123456789')
                i = m.end()
                if '<' in op or '>' in op:
                    redirect = op
                    continue
                if nested and op == ')' and not depth:
                    return
                depth += (op == '(') - (op == ')')
                if op == '\n':
                    for delimiter, strip_tabs, quoted in docs:
                        pieces = []
                        while True:
                            end = text.find('\n', i)
                            line = text[i:] if end < 0 else text[i:end]
                            i = len(text) if end < 0 else end + 1
                            if not quoted and end >= 0 and (len(line) - len(line.rstrip('\\'))) % 2:
                                pieces.append(line[:-1])
                                continue
                            if pieces:
                                pieces.append(line)
                                line = ''.join(pieces)
                                pieces.clear()
                            if (line.lstrip('\t') if strip_tabs else line) == delimiter:
                                break
                            if end < 0:
                                raise ValueError('unclosed heredoc')
                    docs.clear()
                yield 'op', op
            else:
                token = word(redirect in ('<<', '<<-'))
                if redirect in ('<<', '<<-'):
                    docs.append((token[1], redirect == '<<-', token[0] == 'literal'))
                if not redirect:
                    yield token
                redirect = ''
        if nested or docs:
            raise ValueError('unclosed substitution or heredoc')

    pipefail, denied, argv = False, None, []
    # A compound stage can contain several pipelines of its own.
    frames = [['', None, None]]  # closer, guarded command in stage, guarded command in group
    for kind, token in scan():
        control = kind == 'word' and not argv
        opener = CLOSERS.get(token) if control else None
        if opener or (kind == 'op' and token == '('):
            frames.append([opener or ')', None, None])
            continue
        frame = frames[-1]
        closing = (control or kind == 'op') and token == frame[0]
        if control and token in ('!', 'then', 'do', 'else', 'elif'):
            continue
        if kind != 'op' and not closing:
            argv.append(token)
            continue
        if argv:
            if argv[0] == 'set':
                flags = iter(argv[1:])
                for flag in flags:
                    if not re.fullmatch(r'[-+][a-zA-Z]+', flag):
                        break
                    if flag.endswith('o') and next(flags, None) == 'pipefail':
                        pipefail = flag.startswith('-')
            frame[1] = frame[1] or guarded(argv)
            argv.clear()
        frame[2] = frame[2] or frame[1]
        if closing:
            frames.pop()
            frames[-1][1] = frames[-1][1] or frame[2]
        elif token in ('|', '|&') and frame[1] and not pipefail:
            denied = denied or frame[1]
        frame[1] = None
    return None if reads_status else denied


def options(argv, i, takes_value, stop=''):
    prefixes = ('-', '+') if stop == 'cs' else ('-',)
    while i < len(argv) and argv[i] != '-' and argv[i].startswith(prefixes):
        arg = argv[i]
        if arg == '--':
            return i + 1
        if stop and not arg.startswith('--') and any(c in arg[1:] for c in stop):
            break
        i += 1 + (arg in takes_value)
    return i


def script_name(path, name):
    if name in SCRIPTS or (name == 'run.sh' and 'pi-delegate/scripts/' in path):
        return name
    return None


def guarded(argv):
    i = 0
    while i < len(argv):
        path = argv[i]
        name = path.rsplit('/', 1)[-1]
        i += 1
        if ASSIGN.match(path):
            continue
        if script := script_name(path, name):
            return script
        if PYTHON.fullmatch(name):
            i = options(argv, i, {'-W', '-X', '--check-hash-based-pycs'}, 'mc')
            if i + 1 < len(argv) and argv[i] == '-m' and argv[i+1] in MODULES:
                return 'python -m ' + argv[i+1]
        if name == 'uv' and argv[i:i+1] == ['run']:
            i += 1
        elif name in ('bash', 'sh'):
            i = options(argv, i, {'-o', '+o', '-O', '+O'}, 'cs')
            if i < len(argv) and not argv[i].startswith(('-', '+')):
                return script_name(argv[i], argv[i].rsplit('/', 1)[-1])
            return None
        elif name == 'uv' or name not in WRAPPERS:
            return None
        i = options(argv, i, WRAPPERS[name]) + (name == 'timeout')
    return None


def main():
    try:
        event = json.load(sys.stdin)
        if event.get('tool_name') == 'Bash':
            command = event['tool_input']['command']
            if isinstance(command, str) and (name := check(command)):
                print(f'{name} can fail unnoticed in a pipeline; put set -o pipefail; first.', file=sys.stderr)
                return 2
    except Exception:
        pass  # Malformed input must not block a tool call.
    return 0


if __name__ == '__main__':
    sys.exit(main())
