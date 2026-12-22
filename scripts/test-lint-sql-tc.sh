#!/bin/bash
# Behavioural test for lint-sql-tc.sh — the PostToolUse hook whose fields the submit gate blocks on.
#
# Dev-only, run by check-invariants.sh. Offline: a throwaway $HOME, a throwaway testcase tree, and a
# manifest the hook patches. Nothing else on the machine is touched.
#
# Each case is a rule the submit gate can refuse work over. The fixtures are shaped like real corpus
# files, not like the checks — a header check once matched a shape the corpus never uses, and every
# correctly authored testcase failed it.
set -u
export LC_ALL=C

HOOK=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/lint-sql-tc.sh
[ -f "$HOOK" ] || { echo "test-lint-sql-tc: hook not found at $HOOK" >&2; exit 1; }

T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
export CUBRID_TESTCASES="$T/tc"
KEY=CBRD-99999
RUN="$HOME/.cubrid-agent/$KEY"
mkdir -p "$RUN"

# The half-year the hook expects is derived from today, exactly as create-sql's rule says, so this test
# does not rot on 1 January.
HALF="_$(date +%y)_$([ "$(date +%-m)" -le 6 ] && echo 1 || echo 2)h"
BUG_DIR="$CUBRID_TESTCASES/sql/_13_issues/$HALF/cases"
REL_DIR="$CUBRID_TESTCASES/sql/_36_guava/cbrd_99999/cases"
mkdir -p "$BUG_DIR" "$REL_DIR"

T_PASS=0; T_FAIL=0; FAILURES=""
note_fail() { T_FAIL=$((T_FAIL+1)); FAILURES="$FAILURES
    $1"; }

seed_manifest() {  # seed_manifest [issue type]
  if [ $# -eq 1 ]; then printf '{"select":{"issue_type":"%s"}}\n' "$1" > "$RUN/manifest.json"
  else printf '{}\n' > "$RUN/manifest.json"; fi
}
lint() {  # lint <file> -> runs the hook, leaves the manifest patched
  printf '{"tool_input":{"file_path":"%s"}}' "$1" | bash "$HOOK" > "$T/out" 2>&1
}
field() { jq -r --arg k "$1" '(.lint // {}) | if has($k) then (.[$k]|tostring) else "absent" end' "$RUN/manifest.json"; }
expect() {  # expect <name> <field> <want>
  _got=$(field "$2")
  [ "$_got" = "$3" ] && T_PASS=$((T_PASS+1)) || note_fail "$1: lint.$2 is \"$_got\", expected \"$3\""
}
says() {  # says <name> <fragment>
  grep -qF -- "$2" "$T/out" && T_PASS=$((T_PASS+1)) || note_fail "$1: the message never mentions \"$2\""
}

# The shape every corpus testcase uses: block opens on its own line, key on the next.
good_header() {
  printf '/**\n * This test case verifies %s: a thing that must hold.\n *\n * Coverage:\n * 1. The thing.\n */\n' "$1"
}
body_with() {  # body_with <label line> — the same body, with the evaluate label swapped
  printf -- '--+ server-message on\n\nDROP TABLE IF EXISTS t1;\nCREATE TABLE t1(c1 int);\n\n'
  printf '%s\n' "$1"
  printf 'SELECT 1 FROM t1;\n\nDROP TABLE t1;\n\n'
  printf -- '--+ server-message off\n'
}
body() { body_with "evaluate 'Case 1. The thing';"; }

# ── the regression that shipped: a corpus-shaped header must be recognised ─────────────────────────
seed_manifest "Correct Error"
{ good_header CBRD-99999; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "corpus-shaped header" header true
expect "corpus-shaped header" header_no_dashdash true
expect "corpus-shaped header" evaluate true
expect "corpus-shaped header" cleanup true
expect "corpus-shaped header" english_comments true
expect "corpus-shaped header" placement true
expect "corpus-shaped header" header_no_semicolon true
expect "corpus-shaped header" evaluate_quotes true
expect "corpus-shaped header" evaluate_terminator true
expect "corpus-shaped header" prepare_released true
expect "corpus-shaped header" directives true

# ── `--` inside the header stops the case running, so it is a violation, not a style note ──────────
seed_manifest "Correct Error"
{ printf '/**\n * This test case verifies CBRD-99999: digits are masked -- so beware.\n */\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "-- in header" header_no_dashdash false
says   "-- in header" "SQL line comment"

# ── the other bounds ──────────────────────────────────────────────────────────────────────────────
seed_manifest "Correct Error"
{ printf -- '-- CBRD-99999 old style, no block\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "no header block" header false

seed_manifest "Correct Error"
{ good_header CBRD-99999; printf 'DROP TABLE IF EXISTS t1;\nCREATE TABLE t1(c1 int);\nSELECT 1;\nDROP TABLE t1;\n'; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "no evaluate label" evaluate false
# No label at all is one missing label, never a malformed one: both label rules see an empty set here,
# and a grep that reports "some line does not match" for no lines would fail every such file.
expect "  ... and no malformed one" evaluate_quotes true
expect "  ... and no malformed one" evaluate_terminator true

seed_manifest "Correct Error"
{ good_header CBRD-99999; printf "CREATE TABLE t1(c1 int);\nevaluate 'Case 1. x';\nSELECT 1;\n"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "CREATE without DROP IF EXISTS" cleanup false

seed_manifest "Correct Error"
{ good_header CBRD-99999; body; printf -- '-- 한글 주석은 금지다\n'; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "non-English comment" english_comments false

# ── CTP's line splitter: five shapes that make it read the file as something else ──────────────────
# CTP reads a .sql line by line (CTP/sql/.../common/SQLParser.java): it flushes a statement at the
# first line that ENDS in `;`, and it takes a line whose first character is `@`, `$` or `--+` as a
# directive instead of SQL. Every one of these was checked by hand against that java source, twice in
# the same rehearsal. Measured over the 488 corpus `cases/cbrd_*.sql` on 2026-08-13, each rule fires on
# 0 of them, so the fixtures below are ordinary testcases with one thing wrong — not check-shaped ones.

# A `;` inside the header flushes the statement there, so the `/**` comment block never closes.
seed_manifest "Correct Error"
{ printf '/**\n * This test case verifies CBRD-99999: the count stays 1;\n */\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "; ends a header line" header_no_semicolon false
says   "; ends a header line" "never closes"

# An apostrophe inside the label closes the string literal early. Doubling it is the fix, so an even
# count passes: `it''s` is one apostrophe to the server and four on the line.
seed_manifest "Correct Error"
{ good_header CBRD-99999; body_with "evaluate 'Case 1. It's a thing';"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "apostrophe in the label" evaluate_quotes false
says   "apostrophe in the label" "closes early"

seed_manifest "Correct Error"
{ good_header CBRD-99999; body_with "evaluate 'Case 1. It''s a thing';"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "a doubled apostrophe is the fix" evaluate_quotes true

# The label ends with an apostrophe and a semicolon, in that order. `concat(...)` puts `)` between
# them, which is the corpus's second form (379 of 1,577 label lines) and must pass.
seed_manifest "Correct Error"
{ good_header CBRD-99999; body_with "evaluate 'Case 1. The thing'"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "label without the semicolon" evaluate_terminator false
says   "label without the semicolon" "runs into the statement after it"

seed_manifest "Correct Error"
{ good_header CBRD-99999; body_with "evaluate 'Case 1. The thing;'"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "semicolon inside the literal" evaluate_terminator false

seed_manifest "Correct Error"
{ good_header CBRD-99999; body_with "evaluate concat('1. ', 'The thing');"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "the concat label form" evaluate_terminator true
expect "the concat label form" evaluate_quotes true

# A prepared name left allocated leaks into the cases after it. Both release spellings and the
# release-per-name shape are pinned here because the corpus needs all three; the counts are in the hook.
prepare_body() {  # prepare_body [release line]
  printf -- '--+ server-message on\n\nDROP TABLE IF EXISTS t1;\nCREATE TABLE t1(c1 int);\n\n'
  printf "evaluate 'Case 1. The thing';\n"
  printf "PREPARE st FROM 'SELECT 1 FROM t1';\nEXECUTE st;\n"
  [ $# -eq 1 ] && printf '%s\n' "$1"
  printf '\nDROP TABLE t1;\n\n'
  printf -- '--+ server-message off\n'
}
seed_manifest "Correct Error"
{ good_header CBRD-99999; prepare_body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "PREPARE never released" prepare_released false
says   "PREPARE never released" "never released: st"

seed_manifest "Correct Error"
{ good_header CBRD-99999; prepare_body 'DEALLOCATE PREPARE st;'; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "DEALLOCATE PREPARE releases it" prepare_released true

seed_manifest "Correct Error"
{ good_header CBRD-99999; prepare_body 'drop prepare st;'; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "DROP PREPARE releases it too" prepare_released true

# Re-preparing one name and releasing it once is legitimate — two corpus testcases prepare `st` a
# dozen times over — so the rule is per name, not a count that has to balance.
seed_manifest "Correct Error"
{ good_header CBRD-99999
  printf -- '--+ server-message on\n\nDROP TABLE IF EXISTS t1;\nCREATE TABLE t1(c1 int);\n\n'
  printf "evaluate 'Case 1. The thing';\n"
  printf "PREPARE st FROM 'SELECT TO_CHAR(?,?)';\nPREPARE st FROM 'SELECT TO_DATE(?,?)';\n"
  printf 'DEALLOCATE PREPARE st;\n\nDROP TABLE t1;\n\n'
  printf -- '--+ server-message off\n'
} > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "one name prepared twice, released once" prepare_released true

# A line-leading `@`, `$` or `--+` is a directive to CTP, so a typo in one is silent: the line is
# dropped, mangled, or aborts the parse of everything after it.
seed_manifest "Correct Error"
{ good_header CBRD-99999; printf -- '--+ server message on\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "misspelt --+ directive" directives false
says   "misspelt --+ directive" "never applies"

seed_manifest "Correct Error"
{ good_header CBRD-99999; printf '$varchar, $1, $varchar\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "unpaired \$ parameter list" directives false
says   "unpaired \$ parameter list" "after it is dropped"

seed_manifest "Correct Error"
{ good_header CBRD-99999; printf '$varchar, $1, $varchar, $2\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "a paired \$ parameter list" directives true

seed_manifest "Correct Error"
{ good_header CBRD-99999; body_with "evaluate 'Case 1. The thing';"
  printf '@j = %s{ "a": 1 }%s;\n' "'" "'"; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "@ before a colon CTP eats" directives false
says   "@ before a colon CTP eats" "connection id"

# `@i = 1;` has no colon, so CTP leaves it alone; `@t1:` is the connection prefix it is there for.
seed_manifest "Correct Error"
# CTP takes any text between the `@` and the colon as the id, so a hyphen or a dot in the name is a
# connection prefix like any other.
{ good_header CBRD-99999; body; printf '@i = 1;\n@t1: SELECT 1 FROM t1;\n@node-1: SELECT 1 FROM t1;\n'; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "a session variable and a real conn prefix" directives true

# CTP reads `@` as a connection id only where a statement STARTS, so a session variable on a
# continuation line keeps its text — flagging it would fail `select @a, @b:=@a+1 from db_root;` split
# over two lines, which the corpus writes on one.
seed_manifest "Correct Error"
{ good_header CBRD-99999; body
  printf 'SELECT @a,\n@b:=@a+1\nFROM t1;\n'; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "@ continuing a statement" directives true

# ── placement: the issue type alone decides the tree, and an unknown type is not a pass ────────────
seed_manifest "Correct Error"
{ good_header CBRD-99999; body; } > "$REL_DIR/cbrd_99999.sql"
lint "$REL_DIR/cbrd_99999.sql"
expect "bug fix in a release dir" placement false

seed_manifest "Improve Function/Performance"
lint "$REL_DIR/cbrd_99999.sql"
expect "improvement in a release dir" placement true

seed_manifest
{ good_header CBRD-99999; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
expect "no issue type recorded" placement null

# --- comment advice: reported, never recorded, never a violation ---------------------------------
# No gate field bounds the number of comments, and five comment lines once shipped with every gate
# green. The advice quotes the corpus quartile instead of inventing a limit, so it must fire above it,
# stay silent at it, and never be a violation. Nothing advises on the header block's length: the
# rulebook sets none and gives each case its own Coverage line.
never_says() {  # never_says <name> <fragment>
  grep -qF -- "$2" "$T/out" && note_fail "$1: the message says \"$2\" when it should not" || T_PASS=$((T_PASS+1))
}
long_header() {  # long_header <key> <total lines>
  printf '/**\n * This test case verifies %s: a thing that must hold.\n * Coverage:\n' "$1"
  _i=1; while [ "$_i" -le $(( $2 - 4 )) ]; do
    printf ' * %d. Case %d does a thing worth one whole line of prose.\n' "$_i" "$_i"; _i=$((_i+1))
  done
  printf ' */\n'
}
chatty_body() {  # body carrying five inline -- comments
  printf -- '--+ server-message on\n\n-- one\n-- two\n-- three\n-- four\n-- five\n'
  printf 'DROP TABLE IF EXISTS t1;\nCREATE TABLE t1(c1 int);\n\n'
  printf "evaluate 'Case 1. The thing';\nSELECT 1 FROM t1;\n\nDROP TABLE t1;\n\n"
  printf -- '--+ server-message off\n'
}

seed_manifest "Correct Error"
{ good_header CBRD-99999; printf -- '-- one\n-- two\n-- three\n-- four\n'; body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
never_says "four inline comments, the p75 itself, draw no advice" "corpus p75"

{ good_header CBRD-99999; chatty_body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
says   "five inline comments draw advice"   "5 inline"
never_says "  ... and are not a violation"  "convention violations"

# A Coverage line per case makes a long header normal, so its length draws nothing — and a manifest
# from before the cap went loses the field it recorded.
printf '{"select":{"issue_type":"Correct Error"},"lint":{"header_size":false}}\n' > "$RUN/manifest.json"
{ long_header CBRD-99999 25; chatty_body; } > "$BUG_DIR/cbrd_99999.sql"
lint "$BUG_DIR/cbrd_99999.sql"
says       "a 25-line header of Coverage lines: the message still prints" "5 inline"
expect     "  ... and records no header_size"           header_size absent
never_says "  ... and is no 20-line violation"          "max 20"
never_says "  ... and draws no length advice"           "header is 25 lines"
never_says "  ... and says nothing about the Coverage list" "Coverage"

# The rulebook keeps a Correct Error TC's develop path when the TC is backported, so on a release
# branch the file is new to git but its path is on origin/develop. _20_1h is never this half-year.
# The develop copy differs from the backport on purpose: a backport may change the TC.
G="$T/tcg"; OLD=_20_1h
ISSUES="$G/sql/_13_issues"
mkdir -p "$ISSUES/$OLD/cases" "$ISSUES/_20_2h/cases" "$ISSUES/$HALF/cases" "$G/sql/_36_guava/cbrd_99999/cases"
git init -q "$G"
git -C "$G" config user.email t@t
git -C "$G" config user.name t
for f in "$ISSUES/$OLD/cases/cbrd_99999.sql" "$ISSUES/$HALF/cases/cbrd_99999_same.sql" \
         "$G/sql/_36_guava/cbrd_99999/cases/cbrd_99999_rel.sql" "$ISSUES/$OLD/cases/cbrd_99999_old.sql" \
         "$ISSUES/$OLD/cases/cbrd_99999_é.sql"; do
  printf 'SELECT 0;\n' > "$f"
done
git -C "$G" add -A
git -C "$G" commit -q -m develop
git -C "$G" update-ref refs/remotes/origin/develop HEAD
git -C "$G" rm -q --cached "sql/_13_issues/$OLD/cases/cbrd_99999.sql" "sql/_13_issues/$HALF/cases/cbrd_99999_same.sql"
printf 'SELECT 0;\n' > "$ISSUES/$HALF/cases/cbrd_99999_old.sql"
printf 'SELECT 0;\n' > "$ISSUES/_20_2h/cases/cbrd_99999_tnew.sql"
printf 'SELECT 0;\n' > "$ISSUES/$HALF/cases/cbrd_99999_tjoin.sql"
git -C "$G" add "sql/_13_issues/$HALF/cases/cbrd_99999_old.sql" "sql/_13_issues/_20_2h/cases/cbrd_99999_tnew.sql" \
  "sql/_13_issues/$HALF/cases/cbrd_99999_tjoin.sql"
# Points a ref at a child of HEAD whose tree is HEAD's after the given update-index arguments. A
# throwaway index keeps the work tree and the real index as they are.
ref_after() {
  _ref=$1; shift
  GIT_INDEX_FILE="$T/refidx" git -C "$G" read-tree HEAD
  GIT_INDEX_FILE="$T/refidx" git -C "$G" update-index "$@"
  git -C "$G" update-ref "$_ref" "$(git -C "$G" commit-tree "$(GIT_INDEX_FILE="$T/refidx" git -C "$G" write-tree)" -p HEAD -m release)"
}
# Paths only a release branch holds. One of them, cbrd_99999_old.sql, is a name origin/develop holds in
# another half-year: release/10.1 of cubrid-testcases holds four such paths.
_relblob=$(printf 'SELECT 0;\n' | git -C "$G" hash-object -w --stdin)
ref_after refs/remotes/origin/release/11.4 --add \
  --cacheinfo "100644,$_relblob,sql/_13_issues/_20_2h/cases/cbrd_99999_relonly.sql" \
  --cacheinfo "100644,$_relblob,sql/_13_issues/_20_2h/cases/cbrd_99999_trelonly.sql" \
  --cacheinfo "100644,$_relblob,sql/_13_issues/_20_2h/cases/cbrd_99999_old.sql"
printf 'SELECT 0;\n' > "$ISSUES/_20_2h/cases/cbrd_99999_trelonly.sql"
git -C "$G" add "sql/_13_issues/_20_2h/cases/cbrd_99999_trelonly.sql"
# Cases committed on the work branch, dated in 2020 or today. Each commit names only its paths, so what
# else is staged stays out of it. The first commit is also in the history of origin/release/11.3,
# which has removed its case since. log.follow is a user setting that would date a moved case by the
# path it came from.
git -C "$G" config log.follow true
commit_at() {
  _when=$1; shift
  for p in "$@"; do printf 'SELECT 0;\n' > "$G/$p"; done
  git -C "$G" add -- "$@"
  if [ "$_when" = now ]; then git -C "$G" commit -q -m work -- "$@"
  else GIT_AUTHOR_DATE=$_when git -C "$G" commit -q -m work -- "$@"; fi
}
commit_at 2020-12-15T10:00:00 "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_baseref.sql"
ref_after refs/remotes/origin/release/11.3 --force-remove "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_baseref.sql"
commit_at 2020-12-15T10:00:00 "sql/_13_issues/_20_2h/cases/cbrd_99999_c20.sql" "sql/_13_issues/$OLD/cases/cbrd_99999_c20_wrongdir.sql" \
  "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_untracked.sql" "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_readded.sql"
commit_at 2020-07-01T00:30:00+1400 "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_tz.sql"
commit_at 2020-06-20T10:00:00 "sql/_13_issues/$OLD/cases/cbrd_99999_c20_moved.sql"
commit_at now "sql/_13_issues/_20_2h/cases/cbrd_99999_today.sql"
git -C "$G" rm -q --cached "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_untracked.sql"
git -C "$G" rm -q "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_readded.sql"
git -C "$G" commit -q -m work -- "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_readded.sql"
commit_at now "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_readded.sql"
git -C "$G" mv "sql/_13_issues/$OLD/cases/cbrd_99999_c20_moved.sql" "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_moved.sql"
GIT_AUTHOR_DATE=2020-07-05T10:00:00 git -C "$G" commit -q -m work -- \
  "sql/_13_issues/$OLD/cases/cbrd_99999_c20_moved.sql" "sql/_13_issues/_20_2h/cases/cbrd_99999_c20_moved.sql"
NODEV="$T/tcnodev"
mkdir -p "$NODEV/sql/_13_issues/_20_2h/cases"
git init -q "$NODEV"
printf 'SELECT 0;\n' > "$NODEV/sql/_13_issues/_20_2h/cases/cbrd_99999_tnodev.sql"
git -C "$NODEV" add -A

# Writes a Correct Error TC at the given path and lints it.
tc_at() {
  seed_manifest "Correct Error"
  { good_header CBRD-99999; body; } > "$1"
  lint "$1"
}

tc_at "$ISSUES/$OLD/cases/cbrd_99999.sql"
expect     "a backport at its origin/develop path, with other content" placement true
never_says "  ... and is no half-year violation"  "wrong half-year dir"

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_new.sql"
expect "a new case in an old half-year that origin/develop does not hold" placement false
says   "  ... names the half-year rule" "wrong half-year dir"
says   "  ... and says how a backport is told apart" "A backport keeps the path its TC has on origin/develop, and neither origin/develop nor an origin/release/* branch here holds this path — fetch origin if that TC is merged"

tc_at "$ISSUES/_20_2h/cases/cbrd_99999.sql"
expect "a backport in another old half-year than its origin/develop one" placement false
says   "  ... names the develop path, not the current half-year" "origin/develop holds a TC of this file name at sql/_13_issues/$OLD/cases/cbrd_99999.sql, and a backport keeps that path — write it there, not in _20_2h"

tc_at "$ISSUES/$HALF/cases/cbrd_99999.sql"
expect "a backport in this half-year while origin/develop holds its name in another half-year" placement false
says   "  ... and names the path to use" "wrong dir for a backport: origin/develop holds a TC of this file name at sql/_13_issues/$OLD/cases/cbrd_99999.sql, and a backport keeps that path — write it there, not in $HALF"
says   "  ... and how a new case gets out of it" "A new case needs a file name that origin/develop does not hold under sql/_13_issues/"

tc_at "$ISSUES/$HALF/cases/cbrd_99999_é.sql"
expect "  ... also when the file name is not ASCII" placement false

tc_at "$ISSUES/$HALF/cases/cbrd_99999_join.sql"
expect "a new case in this half-year whose file name origin/develop does not hold" placement true

tc_at "$ISSUES/$HALF/cases/cbrd_99999_same.sql"
expect "a backport at its origin/develop path in this half-year" placement true

tc_at "$ISSUES/$HALF/cases/cbrd_99999_rel.sql"
expect "a new case whose file name origin/develop holds only outside _13_issues" placement true

# `git add` must not let a misplaced case through: git tracking a file does not put it on origin/develop.
tc_at "$ISSUES/$HALF/cases/cbrd_99999_old.sql"
expect "a backport git tracks in this half-year while origin/develop holds its name in another half-year" placement false
says   "  ... and names the path to use" "origin/develop holds a TC of this file name at sql/_13_issues/$OLD/cases/cbrd_99999_old.sql"

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_tnew.sql"
expect "a new case git tracks in an old half-year that origin/develop does not hold" placement false
says   "  ... names the half-year rule" "wrong half-year dir"

tc_at "$ISSUES/$OLD/cases/cbrd_99999_old.sql"
expect "an edit to a tracked case at its origin/develop path in an old half-year" placement true

tc_at "$ISSUES/$HALF/cases/cbrd_99999_tjoin.sql"
expect "a new case git tracks in this half-year whose file name origin/develop does not hold" placement true

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_relonly.sql"
expect     "an edit git does not track yet to a case only origin/release/* holds, at its path in an old half-year" placement true
never_says "  ... and is no half-year violation" "wrong half-year dir"

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_trelonly.sql"
expect "an edit to a tracked case only origin/release/* holds, at its path in an old half-year" placement true

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_old.sql"
expect     "a case at its origin/release/* path while origin/develop holds its name in another half-year" placement true
never_says "  ... and is no misplaced backport" "wrong dir for a backport"

tc_at "$NODEV/sql/_13_issues/_20_2h/cases/cbrd_99999_tnodev.sql"
expect "a tracked case in an old half-year of a clone without origin/develop" placement true

tc_at "$NODEV/sql/_13_issues/_20_2h/cases/cbrd_99999_nodev.sql"
expect "a case git does not track in an old half-year of a clone without origin/develop" placement false
says   "  ... names the half-year rule" "wrong half-year dir"

tc_at "$BUG_DIR/cbrd_99999.sql"
never_says "a case outside any git clone prints no git error" "fatal:"

# A case goes in the half-year it is written in, and a case already committed was written then.
tc_at "$ISSUES/_20_2h/cases/cbrd_99999_c20.sql"
expect     "an edit to a case first committed in 2020's second half, in _20_2h" placement true
never_says "  ... and is no half-year violation" "wrong half-year dir"

tc_at "$ISSUES/$OLD/cases/cbrd_99999_c20_wrongdir.sql"
expect "a case first committed in 2020's second half, in $OLD" placement false
says   "  ... names the half-year of that commit" "a new case goes in _20_2h"

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_today.sql"
expect "a case first committed today, in an old half-year" placement false
says   "  ... names this half-year" "a new case goes in $HALF"

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_c20_untracked.sql"
expect "a case committed in 2020 that git no longer tracks, in _20_2h" placement false

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_c20_readded.sql"
expect "a case first committed in 2020, removed and committed again today, in _20_2h" placement true

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_c20_moved.sql"
expect "a case first committed in $OLD and moved into _20_2h in July 2020, under log.follow" placement true

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_c20_tz.sql"
expect "a case committed on 1 July 2020 by its author's clock, 30 June in UTC, in _20_2h" placement true

tc_at "$ISSUES/_20_2h/cases/cbrd_99999_c20_baseref.sql"
expect "a case whose 2020 commit origin/release/* also has and has removed since, in _20_2h" placement true

tc_at "$ISSUES/$HALF/cases/cbrd_99999_relonly.sql"
expect     "a case in this half-year whose name only origin/release/* holds, at another path" placement true
never_says "  ... and is no misplaced backport" "wrong dir for a backport"

# Not fixed yet: the manifest is per issue, so the case file written last sets lint.*.
tc_at "$ISSUES/$HALF/cases/cbrd_99999.sql"
{ good_header CBRD-99999; body; } > "$ISSUES/$HALF/cases/cbrd_99999_join.sql"
lint "$ISSUES/$HALF/cases/cbrd_99999_join.sql"
expect "a misplaced case file, then a well-placed one of the same issue" placement true

# ── the session mark ─────────────────────────────────────────────────────────────────────────────
# gate-stop.sh reads $HOME state, so it needs to know whether THIS session touched a testcase. This
# hook is where that is first known. Marking a session that only wrote unrelated files would put the
# reminder back into every project on the machine.
MARKS="$HOME/.cubrid-agent/sessions"
rm -rf "$MARKS"
seed_manifest
printf '{"session_id":"sess-A","tool_input":{"file_path":"%s"}}' "$BUG_DIR/cbrd_99999.sql" > "$T/in"
: > "$BUG_DIR/cbrd_99999.sql"
bash "$HOOK" < "$T/in" > /dev/null 2>&1
[ -f "$MARKS/sess-A" ] && T_PASS=$((T_PASS+1)) || note_fail "linting a TC .sql marks the session"

rm -rf "$MARKS"
printf '%s\n' "x" > "$T/notes.txt"
printf '{"session_id":"sess-B","tool_input":{"file_path":"%s"}}' "$T/notes.txt" \
  | bash "$HOOK" > /dev/null 2>&1
[ -e "$MARKS/sess-B" ] && note_fail "a write outside the testcases tree must not mark the session" \
  || T_PASS=$((T_PASS+1))

if [ "$T_FAIL" -eq 0 ]; then
  printf 'lint-sql-tc: %d/%d\n' "$T_PASS" "$T_PASS"
  exit 0
else
  printf 'lint-sql-tc: %d passed, %d FAILED%s\n' "$T_PASS" "$T_FAIL" "$FAILURES"
  exit 1
fi
