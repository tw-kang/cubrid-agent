#!/bin/bash
# resolve-ticket.sh — close a local tracker ticket (docs/agents/issue-tracker.md, Resolve 2).
#
#   resolve-ticket.sh <ticket file> <session name>
#
# Dev-only. Refuses while
#   - a line of the last round starts with `- [ ]`: the last round runs from the last `## 재오픈` heading
#     on, or is the whole file; a quoted `> - [ ]` does not count,
#   - no line but a heading in the last `## Answer` section names /code-review,
#   - a `## 재오픈` section comes after the last Answer,
#   - the last Answer names an evidence script `<x>.sh` whose `<x>.out` is older than the script, or
#   - the last Answer cites a section `[A1]`, in backticks, that no `.out` it names has as a section head
#     (`[A1] …` or `== [A1]` at the start of a line).
#   An evidence script is one with an `.out` beside it in `tools/` next to the ticket's `issues/`, named as
#   `<x>.sh` or `tools/<x>.sh`, or in another feature's, named as `.scratch/<feature>/tools/<x>.sh`.
#   The first line that names one is the legend, which shows the citation form with an example name, so
#   its names are not checked. A section name is capitals and digits, or capitals and a digit and then
#   letters, digits or `-` (`R1`, `RG`, `E4b`, `M3-at-1fad648`); `[Unreleased]` and `[CUBRIDQA-1663]` are
#   no names. A name with no backticks is not checked: Answers also write `[P4]` and `[I18N]` for other
#   things. Every name cited in backticks is looked up in the `.out` files, so an Answer quotes the output
#   of a script with no `.out` without that form.
# Otherwise writes `resolved (<session name>, <date>)` into the Status line, keeping a chain behind
# ` · 이전: ` when the value holds 재오픈, and prints that line.
# Exit 0 = resolved. 1 = refused, each reason listed. 2 = bad input or no Status line.
set -u

[ $# -eq 2 ] && [ -n "$2" ] || { echo "usage: resolve-ticket.sh <ticket file> <session name>" >&2; exit 2; }
[ -f "$1" ] || { echo "resolve-ticket: no ticket file $1" >&2; exit 2; }

exec python3 -I - "$@" "$(date '+%Y-%m-%d %H:%M')" <<'PY'
import os, re, sys

path, session, now = sys.argv[1:4]
lines = open(path, encoding='utf-8').read().split('\n')
status = next(((i, m[1], m[2]) for i, l in enumerate(lines)
               if (m := re.match(r'(\*\*Status:\*\* |Status: )(.*)', l))), None)
if not status:
    print(f'resolve-ticket: {path} has no "Status:" or "**Status:**" line', file=sys.stderr)
    sys.exit(2)

heads = [i for i, l in enumerate(lines) if l.startswith('## ')]
answers = [i for i in heads if lines[i].startswith('## Answer')]
reopens = [i for i in heads if lines[i].startswith('## 재오픈')]
start = reopens[-1] if reopens else 0
problems = [f'{i}: {l}' for i, l in enumerate(lines[start:], start + 1) if re.match(r'- \[ \]', l)]
if not answers:
    problems.append('no "## Answer" section')
elif reopens and reopens[-1] > answers[-1]:
    problems.append(f'{reopens[-1] + 1}: {lines[reopens[-1]]} — no Answer after it')
else:
    a = answers[-1]
    end = next((i for i in heads if i > a), len(lines))
    if not any('/code-review' in l and not l.startswith('#') for l in lines[a + 1:end]):
        problems.append(f'{a + 1}: {lines[a]} — names no /code-review run')
    feature = os.path.dirname(os.path.dirname(os.path.abspath(path)))
    script = re.compile(r'(?:\.scratch/([\w.-]+)/)?(?:tools/)?(\w[\w.-]*)\.sh\b')
    section = r'[A-Z][A-Z0-9]*(?:[0-9][A-Za-z0-9-]*)?'
    outs, sections, legend = [], set(), None
    for n, l in enumerate(lines[a + 1:end], a + 2):
        for other, stem in script.findall(l):
            base = os.path.join(os.path.dirname(feature), other) if other else feature
            sh, out = (os.path.join(base, 'tools', stem + x) for x in ('.sh', '.out'))
            if out in outs or not os.path.isfile(out):
                continue
            legend = legend or n
            outs.append(out)
            if os.path.isfile(sh) and os.path.getmtime(out) < os.path.getmtime(sh):
                problems.append(f'{os.path.relpath(out)} is older than {os.path.basename(sh)}'
                                ' — run the script again')
            for o in open(out, encoding='utf-8', errors='replace'):
                if m := re.match(rf'(?:== )?\[({section})\]', o):
                    sections.add(m[1])
    names = ', '.join(os.path.basename(o) for o in outs)
    for n, l in enumerate(lines[a + 1:end], a + 2):
        if not outs or n == legend:
            continue
        for name in dict.fromkeys(re.findall(rf'`\[({section})\]`', l)):
            if name not in sections:
                problems.append(f'{n}: cites [{name}], which is no section of {names}')
if problems:
    print('refused: ' + path, *problems, sep='\n  ')
    sys.exit(1)

i, head, value = status
lines[i] = f'{head}resolved ({session}, {now})' + (f' · 이전: {value}' if '재오픈' in value else '')
# .scratch/ is not in git: a write cut short would lose the ticket.
with open(path + '.tmp', 'w', encoding='utf-8') as fh:
    fh.write('\n'.join(lines))
os.replace(path + '.tmp', path)
print(lines[i])
PY
