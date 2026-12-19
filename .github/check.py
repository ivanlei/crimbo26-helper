#!/usr/bin/env python3
"""Checks for this repository. Run: python3 .github/check.py

Three of them, and the third is the one that matters most here. This code was
extracted from a larger private repository, and a comment is exactly the kind of
thing that carries a reference back out with it -- a helper only that repository
has, a stylesheet that is not here, a name in an example. So the check reads the
whole tree and fails on anything of the sort, rather than relying on somebody
reading every comment again.

WHY THE NAMES ARE NOT IN THIS FILE. A list of words that must not be published,
published in the repository, is the leak it was meant to prevent -- the check
would be the one file naming them. So this file carries only the SHAPES that are
wrong wherever they appear, and reads the specific words from
.github/private-names.txt, which is in .gitignore and stays on the maintainer's
own machine. With no such file the shape checks still run; with one, every word
in it is banned too.
"""
import pathlib, re, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SELF = pathlib.Path(__file__).resolve()
NAMES = ROOT / '.github' / 'private-names.txt'
fail = []

# ------------------------------------------------------- 1. the JS parses
js = sorted(ROOT.glob('relay/*.js'))
for f in js:
	r = subprocess.run(['node', '--check', str(f)], capture_output=True, text=True)
	if r.returncode:
		fail.append('%s does not parse:\n%s' % (f.name, r.stderr.strip()))

# ------------------------------------- 2. every asset asked for is present
# A name in the override has to be a file in relay/, or the page quietly gets a
# 404 for a stylesheet and renders unstyled.
#
# Only the call sites: the two helpers' own bodies contain a quoted tag, so the
# name is required to look like a filename rather than be the first string seen.
ash = (ROOT / 'relay' / 'crimbo26.ash').read_text()
asked = set(re.findall(r'ehlStyleLink\("([\w.\-]+)"\)', ash))
asked |= set(re.findall(r'ehlScriptTag\([^,]+,\s*"([\w.\-]+)"\)', ash))
if len(asked) < 4:
	fail.append('only found %d asset names in crimbo26.ash; the check is broken'
		% len(asked))
# The gear button calls a local ASH script directly, outside the page tags.
for f in js:
	asked.update(re.findall(r"""fetch\(['"]/([\w.-]+\.ash)['"]""", f.read_text()))
for name in sorted(asked):
	if not (ROOT / 'relay' / name).exists():
		fail.append('missing relay/%s' % name)

# ----------------------------------- 3. nothing points outside this repo
# Shapes first: a secret does not have to be a word somebody remembered to list.
SHAPES = [
	(r'[0-9a-f]{32}',                   'something shaped like a session hash'),
	(r'pwd\s*=\s*["\']?[0-9a-f]{8,}',   'something shaped like a password hash'),
	(r'\b[\w.+-]+@[\w-]+\.[\w.]+\b',    'an email address'),
	(r'https?://(?!github\.com/kolmafia|kol\.coldfront|wiki\.kingdomofloathing)'
	 r'[\w.-]+',                        'a link to somewhere unexpected'),
]
patterns = list(SHAPES)
if NAMES.exists():
	for raw in NAMES.read_text().splitlines():
		word = raw.split('#')[0].strip()
		if word:
			patterns.append((word, 'a name from .github/private-names.txt'))

# This file names the shapes, so it is excluded from its own scan; the names
# file is excluded because it is a list of what not to say, not something said.
#
# LICENSE IS EXCLUDED TOO, and only it. A copyright holder has to be named, and
# naming one is a decision taken once and on purpose -- unlike a name that turns
# up in a comment, which is the accident this check exists to catch. Exempting
# the one file is why the holder's name can stay in the names list at all, and
# so stay banned everywhere else.
skip = {SELF, NAMES.resolve(), (ROOT / 'LICENSE').resolve()}
for f in sorted(ROOT.rglob('*')):
	if not f.is_file() or f.resolve() in skip: continue
	if '.git/' in str(f): continue
	try: text = f.read_text()
	except (UnicodeDecodeError, IsADirectoryError): continue
	for pat, why in patterns:
		for m in re.finditer(pat, text, re.I):
			line = text[:m.start()].count('\n') + 1
			fail.append('%s:%d names %s: "%s"'
				% (f.relative_to(ROOT), line, why, m.group(0)))

if fail:
	print('FAILED')
	for f in fail: print('  ' + f)
	sys.exit(1)
names = len(patterns) - len(SHAPES)
print('ok: %d js files parse; every asset present; nothing points outside this '
	'repo (%d name%s checked)' % (len(js), names, '' if names == 1 else 's'))
