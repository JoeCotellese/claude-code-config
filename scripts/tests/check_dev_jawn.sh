#!/bin/bash
# ABOUTME: Acceptance test for issue #26 (dev-jawn workflow plugin).
# ABOUTME: Checks the file/grep invariants that map to the issue's acceptance criteria; fails until dev-jawn ships.

# Derived from #26 acceptance criteria at the Definition of Ready gate, before
# implementation. Runs the shell-checkable invariants. The runtime-toggle
# criteria (AC1/AC3/AC4) are [manual] in a live Claude Code session; this script
# provides their automatable proxies where one exists.

set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

PLUGIN="plugins/dev-jawn"
SKILLS="$PLUGIN/skills"
HOOK="$PLUGIN/hooks/workflow-policy.sh"
PHASE_SKILLS="spec ready ui-design architecture implement dod submit retro create-goal autopilot"

fail=0
pass() { printf 'PASS  %s\n' "$1"; }
bad()  { printf 'FAIL  %s\n' "$1"; fail=1; }

# AC8 — plugin subtree exists with all ten skills, WORKFLOW.md, cpr, and the hook.
for s in $PHASE_SKILLS; do
    if [ -f "$SKILLS/$s/SKILL.md" ]; then pass "AC8 skill present: $s"; else bad "AC8 skill missing: $s"; fi
done
[ -f "$SKILLS/WORKFLOW.md" ]        && pass "AC8 WORKFLOW.md present"        || bad "AC8 WORKFLOW.md missing"
[ -f "$PLUGIN/commands/cpr.md" ]    && pass "AC8 cpr command present"        || bad "AC8 cpr command missing"
[ -x "$HOOK" ]                      && pass "AC8 workflow-policy.sh executable" || bad "AC8 workflow-policy.sh missing or not executable"

# /handoff ships inside the plugin, not as a loose top-level skill, so it
# toggles with dev-jawn and shows up as dev-jawn:handoff.
[ -f "$SKILLS/handoff/SKILL.md" ]   && pass "HANDOFF skill present in plugin"  || bad "HANDOFF skill missing from $SKILLS/handoff"
[ ! -e "skills/handoff" ]           && pass "HANDOFF no top-level copy"        || bad "HANDOFF top-level skills/handoff still exists"

# AC2 — no absolute ~/.claude/skills path coupling remains inside the plugin.
if [ -d "$PLUGIN" ]; then
    if grep -rlq '~/.claude/skills' "$PLUGIN" 2>/dev/null; then
        bad "AC2 absolute ~/.claude/skills refs remain in $PLUGIN"
    else
        pass "AC2 no ~/.claude/skills refs in $PLUGIN"
    fi
else
    bad "AC2 $PLUGIN does not exist"
fi

# AC5 — CLAUDE.md carve-out: no workflow-specific policy remains.
if grep -q 'Git Workflow (CRITICAL)' CLAUDE.md 2>/dev/null; then
    bad "AC5 CLAUDE.md still contains 'Git Workflow (CRITICAL)' section"
else
    pass "AC5 CLAUDE.md has no 'Git Workflow (CRITICAL)' section"
fi
if grep -q 'invoke a phase skill IMMEDIATELY' CLAUDE.md 2>/dev/null; then
    bad "AC5 CLAUDE.md still contains phase-routing rule"
else
    pass "AC5 CLAUDE.md has no phase-routing rule"
fi

# AC3 (proxy) — the hook emits the workflow policy markers when run standalone.
# Run it against a marker-free temp dir so this checks the hook's DEFAULT injection behavior,
# independent of whether the repo it executes in has opted into quiet mode (dev-jawn: quiet in
# CLAUDE.md). Without this, marking this repo quiet would falsely fail AC3.
if [ -x "$HOOK" ]; then
    AC3_TMP="$(mktemp -d)"
    out="$(CLAUDE_PROJECT_DIR="$AC3_TMP" "$HOOK" 2>/dev/null)"
    rm -rf "$AC3_TMP"
    echo "$out" | grep -qi 'never commit' && echo "$out" | grep -qiE 'phase skill|/ready|/implement' \
        && pass "AC3 hook output carries never-commit + phase-routing policy" \
        || bad "AC3 hook output missing policy markers"
else
    bad "AC3 hook not runnable"
fi

# AC6 — stale atlassian MCP PreToolUse hook removed.
if grep -q 'mcp__mcp-atlassian__' .claude-plugin/plugin.json 2>/dev/null; then
    bad "AC6 stale mcp__mcp-atlassian__ matcher still in plugin.json"
else
    pass "AC6 no mcp__mcp-atlassian__ matcher in plugin.json"
fi

# AC7 — marketplace lists dev-jawn as an installable plugin.
if grep -q 'dev-jawn' .claude-plugin/marketplace.json 2>/dev/null; then
    pass "AC7 marketplace.json lists dev-jawn"
else
    bad "AC7 marketplace.json does not list dev-jawn"
fi

# --- Code review consolidation: one review, in /submit ---
# Reverting any part of the consolidation flips one of these to FAIL.

IMPL="$SKILLS/implement/SKILL.md"
SUBMIT="$SKILLS/submit/SKILL.md"
AGENTS="$PLUGIN/agents"

# /implement no longer reviews its own work.
if grep -q '^### Step .*: Code Review' "$IMPL"; then
    bad "CR /implement still has a Code Review step"
else
    pass "CR /implement has no Code Review step"
fi
for r in swift-swiftui-reviewer python-code-reviewer cpp-qt-reviewer; do
    if grep -q "$r" "$IMPL"; then
        bad "CR /implement still routes to $r"
    else
        pass "CR /implement does not route to $r"
    fi
done

# The TDD compliance check moved rather than being deleted.
if grep -q 'Tests should appear in commits' "$SUBMIT"; then
    pass "CR TDD compliance check lives in /submit"
else
    bad "CR TDD compliance check lost in the move"
fi

# /submit delegates the generic sweep to the built-in code-review skill.
if grep -q 'skill="code-review"' "$SUBMIT"; then
    pass "CR /submit invokes the built-in code-review skill"
else
    bad "CR /submit does not invoke the built-in code-review skill"
fi
for tier in 'effort/S.*code-review low' 'effort/M.*code-review medium' 'effort/L.*code-review high'; do
    if grep -Eq "$tier" "$SUBMIT"; then
        pass "CR /submit maps $(echo "$tier" | cut -d. -f1)"
    else
        bad "CR /submit missing tier mapping: $tier"
    fi
done

# Lens A and Lens C are real agents with their own effort, namespaced for the plugin.
for a in acceptance-criteria-reviewer test-adequacy-reviewer; do
    if [ -f "$AGENTS/$a.md" ]; then pass "CR agent present: $a"; else bad "CR agent missing: $a"; fi
    # `effort:` is a SKILL key. On an agent it is not merely ignored: it kept both
    # of these from registering at all (#56). Depth comes from `model:` instead.
    if grep -q "^effort:" "$AGENTS/$a.md" 2>/dev/null; then
        bad "AGENT $a still carries the invalid effort key"
    else
        pass "AGENT $a has no effort key"
    fi
    if grep -Eq "^model: *[a-z]" "$AGENTS/$a.md" 2>/dev/null; then
        pass "AGENT $a pins a model"
    else
        bad "AGENT $a does not pin a model; committee depth follows the session"
    fi
    for k in name description tools; do
        if grep -q "^$k:" "$AGENTS/$a.md" 2>/dev/null; then
            pass "AGENT $a declares $k"
        else
            bad "AGENT $a is missing required key $k"
        fi
    done
    if grep -q "subagent_type=\"dev-jawn:$a\"" "$SUBMIT"; then
        pass "CR /submit calls $a by its namespaced type"
    else
        bad "CR /submit does not call dev-jawn:$a"
    fi
    # A review request reads as "produce findings" unless the prompt says an empty
    # result is acceptable. Each speculative finding costs /submit a fix round.
    if grep -q '^## When there is nothing to report' "$AGENTS/$a.md" 2>/dev/null \
        && grep -q 'BLOCKING: 0` is a correct' "$AGENTS/$a.md"; then
        pass "BAR $a says an empty result is correct"
    else
        bad "BAR $a never says an empty result is correct"
    fi
done

# /submit briefs every lens that zero findings is a correct result.
if grep -q 'Zero findings is a correct result' "$SUBMIT"; then
    pass "BAR /submit lens brief permits an empty result"
else
    bad "BAR /submit lens brief never permits an empty result"
fi

# /submit orchestrates; depth lives in the reviewers.
if grep -q '^effort: low' "$SUBMIT"; then
    pass "CR /submit runs at effort: low"
else
    bad "CR /submit is not at effort: low"
fi

# --- Issue #53: domain gate is enrichment, not a blocker ---
# Reverting the SKILL.md or detector change flips one of these to FAIL.

DETECT="$SKILLS/submit/scripts/detect_project_domain.sh"

# AC1 — an unknown domain continues the committee instead of stopping it.
if grep -Eq 'unknown.*\bSTOP\b' "$SUBMIT"; then
    bad "DOMAIN unknown still routes to STOP in /submit"
else
    pass "DOMAIN unknown does not stop submit"
fi
if grep -Eiq 'unknown.*(continue|acknowledg)' "$SUBMIT"; then
    pass "DOMAIN unknown routes to acknowledge-and-continue"
else
    bad "DOMAIN unknown has no acknowledge-and-continue route"
fi
# AC1 also forbids prompting the user. "continue" alone is satisfiable by
# "ask which reviewer before you continue", which reinstates the prompt.
if grep -Eiq 'unknown.*(ask the user|ask which|which reviewer)' "$SUBMIT"; then
    bad "DOMAIN unknown still prompts the user to pick a reviewer"
else
    pass "DOMAIN unknown does not prompt for a reviewer"
fi

# AC2 — the error handling table carries the collision case, not an unknown stop.
if grep -Eq '^\|.*unknown.*\bSTOP\b' "$SUBMIT"; then
    bad "DOMAIN error table still stops on unknown"
else
    pass "DOMAIN error table has no unknown stop"
fi
if grep -Eiq '^\|.*ambiguous.*STOP' "$SUBMIT"; then
    pass "DOMAIN error table stops on ambiguous"
else
    bad "DOMAIN error table missing ambiguous stop row"
fi

# AC3 — the real reviewer routes survive the change.
for pair in "swift:swift-swiftui-reviewer" "cpp-qt:cpp-qt-reviewer"; do
    dom="${pair%%:*}"; rev="${pair##*:}"
    if grep -Eq "\`$dom\`.*$rev" "$SUBMIT"; then
        pass "DOMAIN route intact: $dom -> $rev"
    else
        bad "DOMAIN route broken: $dom does not map to $rev"
    fi
done

# Python has no dedicated reviewer (#167): it continues like unknown.
if grep -Eq '^- `python` → no dedicated reviewer.*continue' "$SUBMIT" \
   && ! grep -rq 'python-code-reviewer' "$SKILLS"; then
    pass "DOMAIN python continues without a dedicated reviewer"
else
    bad "DOMAIN python does not continue, or still names python-code-reviewer"
fi

# AC4 — the detector reports a collision instead of resolving by precedence.
if [ -f "$DETECT" ]; then
    D_TMP="$(mktemp -d)"
    : > "$D_TMP/Package.swift"
    : > "$D_TMP/pyproject.toml"
    d_out="$(bash "$DETECT" "$D_TMP" 2>/dev/null)"
    rm -rf "$D_TMP"
    if printf '%s' "$d_out" | grep -q '^ambiguous:' \
       && printf '%s' "$d_out" | grep -q 'swift' \
       && printf '%s' "$d_out" | grep -q 'python'; then
        pass "DOMAIN detector reports collision (got: $d_out)"
    else
        bad "DOMAIN detector did not report collision (got: $d_out)"
    fi

    # Single-domain and no-domain detection must still work.
    for pair in "Package.swift:swift" "pyproject.toml:python" "app.pro:cpp-qt"; do
        marker="${pair%%:*}"; want="${pair##*:}"
        D_TMP="$(mktemp -d)"
        : > "$D_TMP/$marker"
        got="$(bash "$DETECT" "$D_TMP" 2>/dev/null)"
        rm -rf "$D_TMP"
        if [ "$got" = "$want" ]; then
            pass "DOMAIN detector single-domain $want"
        else
            bad "DOMAIN detector $marker returned '$got', want '$want'"
        fi
    done
    D_TMP="$(mktemp -d)"
    got="$(bash "$DETECT" "$D_TMP" 2>/dev/null)"
    rm -rf "$D_TMP"
    if [ "$got" = "unknown" ]; then
        pass "DOMAIN detector empty repo is unknown"
    else
        bad "DOMAIN detector empty repo returned '$got', want 'unknown'"
    fi
else
    bad "DOMAIN detector script missing: $DETECT"
fi

# AC5 — ambiguous is the only domain condition that stops a submission.
if grep -Eq '^- `ambiguous:[^→]*→ *\bSTOP\b' "$SUBMIT"; then
    pass "DOMAIN stop is reserved for the ambiguous case"
else
    bad "DOMAIN ambiguous route does not STOP /submit"
fi
# The arrow anchor alone is direction-blind: "ambiguous domains never STOP"
# matches a bare `.*STOP` pattern. Guard the negation explicitly.
if grep -Eiq 'ambiguous.*(never|not|no longer|does not).*\bSTOP\b' "$SUBMIT"; then
    bad "DOMAIN skill states ambiguous does not STOP"
else
    pass "DOMAIN ambiguous STOP is not negated"
fi


# --- Issue #55: the generic sweep must review a real diff ---
# /submit runs the committee at Step 3. With no target /code-review resolves to the
# upstream diff, which can be empty, so the sweep names its target.

# AC1 — the invocation names an explicit target.
if grep -Eq 'skill="code-review".*args=.*(BRANCH|branch)' "$SUBMIT"; then
    pass "CR submit passes an explicit target to code-review"
else
    bad "CR submit passes no target to code-review (reviews an empty diff)"
fi

# AC3 — the sweep reviews a pushed branch through an open draft PR and posts its
# findings there. Draft creation must come before the sweep, or --comment has no PR.
draft_line=$(grep -n 'gh pr create --draft' "$SUBMIT" | head -1 | cut -d: -f1)
cr_line=$(grep -n 'skill="code-review"' "$SUBMIT" | head -1 | cut -d: -f1)
if [ -n "$draft_line" ] && [ -n "$cr_line" ] && [ "$draft_line" -lt "$cr_line" ]; then
    pass "CR submit opens the draft PR before the code-review sweep"
else
    bad "CR submit does not open a draft PR before the code-review sweep"
fi
if grep -Eq 'skill="code-review".*args=.*--comment' "$SUBMIT"; then
    pass "CR submit posts code-review findings to the PR with --comment"
else
    bad "CR submit does not post code-review findings to the PR"
fi
if awk '/^### Step 6:/{on=1} /^### Step 7:/{on=0} on' "$SUBMIT" | grep -q 'gh pr ready'; then
    pass "CR submit marks the draft ready after the committee"
else
    bad "CR submit never marks the draft PR ready"
fi
# The branch is on the remote since Step 3, so a rebase in Step 5 rewrites pushed
# history: a plain push after it is always rejected.
if awk '/^### Step 5:/{on=1} /^### Step 6:/{on=0} on' "$SUBMIT" | grep -q 'git push --force-with-lease'; then
    pass "CR submit force-pushes with lease after the Step 5 rebase"
else
    bad "CR submit pushes a rebased, already-pushed branch without --force-with-lease"
fi

# AC4 — a sweep that reviewed nothing is blocking, not a pass.
if grep -Eiq '(empty diff|reviewed nothing|no diff to review).*blocking|blocking.*(empty diff|reviewed nothing|no diff to review)' "$SUBMIT"; then
    pass "CR empty review is treated as blocking in the prose"
else
    bad "CR empty review is not named as blocking"
fi
if grep -Eq '^\|.*(empty|no diff|reviewed nothing).*\bSTOP\b' "$SUBMIT"; then
    pass "CR error table stops on an empty review"
else
    bad "CR error table has no row for an empty review"
fi


# AC4 (#56) — the skill must not still claim the agents carry their own effort.
if grep -q "each with its own" "$SUBMIT" && grep -q "effort: high" "$SUBMIT"; then
    bad "AGENT /submit still claims the lenses carry effort: high"
else
    pass "AGENT /submit does not claim the lenses carry their own effort"
fi


# --- A second /submit on an open PR goes to the review loop, not the committee ---
# The committee reviews once, when the PR is created. Fixes are confirmed in the
# review loop. That only holds if the existing-PR check runs before the sweep.
pr_line=$(grep -n 'gh pr list --head' "$SUBMIT" | head -1 | cut -d: -f1)
sweep_line=$(grep -n 'skill="code-review"' "$SUBMIT" | head -1 | cut -d: -f1)
if [ -n "$pr_line" ] && [ -n "$sweep_line" ] && [ "$pr_line" -lt "$sweep_line" ]; then
    pass "RESUBMIT existing-PR check runs before the code-review sweep"
else
    bad "RESUBMIT existing-PR check runs after the sweep; a second /submit re-reviews"
fi
# The resubmit skip drops only the committee and PR creation. Skipping further
# leaves local fixes unpushed and new commits past the Definition of Done.
# The skip keys off draft state: a draft PR is one /submit opened and the committee
# has not finished, so it still gets the committee.
if grep -Eq 'no longer a draft.*skip Step 3.*and Step 6' "$SUBMIT" && grep -Eq 'Steps 2, 4, and 5 still run' "$SUBMIT"; then
    pass "RESUBMIT skips only the committee and PR creation"
else
    bad "RESUBMIT skip also bypasses the DoD, tests, or push"
fi

# --- Issue #101: a committee fix reruns scoped tests, not the whole suite ---
# Step 4's unscoped "re-run the unit suite" sent a one-enum fix through two full
# suites as its TDD red step. Pull Step 4 out and check it scopes the reruns.
STEP4=$(awk '/^### Step 4:/{on=1} /^### Step 5:/{on=0} on' "$SUBMIT")
if printf '%s\n' "$STEP4" | grep -Eqi 'test-first' && printf '%s\n' "$STEP4" | grep -Eqi 'single-test command'; then
    pass "SCOPE committee fixes are driven test-first with the single-test command"
else
    bad "SCOPE Step 4 does not drive committee fixes test-first with scoped runs"
fi
if printf '%s\n' "$STEP4" | grep -Eqi 'build' && printf '%s\n' "$STEP4" | grep -Eqi 'tests covering the touched files'; then
    pass "SCOPE a committee fix is checked by a build plus the touched files' tests"
else
    bad "SCOPE Step 4 does not limit the post-fix check to a build plus touched tests"
fi
if printf '%s\n' "$STEP4" | grep -Eqi 'full suite only when'; then
    pass "SCOPE Step 4 names when the full suite reruns"
else
    bad "SCOPE Step 4 reruns the full suite on any non-test change"
fi

# --- Issue #103: code-review findings are triaged by severity and proven by a red test ---
# Blocking on every correctness finding halted submissions on unreachable bugs and let
# fixes land with no test showing the bug existed. Triage lives in its own reference.
TRIAGE="$SKILLS/submit/references/finding-triage.md"
if [ -f "$TRIAGE" ]; then
    pass "TRIAGE finding-triage.md exists"
else
    bad "TRIAGE $TRIAGE missing"
fi
TRIAGE_TXT="$(cat "$TRIAGE" 2>/dev/null)"
for sev in S1 S2 S3; do
    printf '%s\n' "$TRIAGE_TXT" | grep -Eq "\*\*$sev\*\*" \
        && pass "TRIAGE defines severity $sev" \
        || bad "TRIAGE does not define severity $sev"
done
if printf '%s\n' "$TRIAGE_TXT" | grep -q 'failure_scenario' \
    && printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'unfixed branch' \
    && printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'before any fix'; then
    pass "TRIAGE requires a test from failure_scenario run on the unfixed branch before any fix"
else
    bad "TRIAGE has no reproduction gate on the unfixed branch"
fi
if printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'passes on the unfixed branch.*false positive' \
    && printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'delete the test'; then
    pass "TRIAGE a test passing on the unfixed branch is a false positive, logged, dropped, test deleted"
else
    bad "TRIAGE does not drop false positives and delete their tests"
fi
if printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'S1 before S2' \
    && printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'red, fix, green' \
    && printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'scoped Step 4 rerun'; then
    pass "TRIAGE fixes S1 before S2 with red, fix, green, then the scoped Step 4 rerun"
else
    bad "TRIAGE fix loop lacks severity order or the red-fix-green-rerun sequence"
fi
if printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'S1 that cannot be expressed as a test.*(stop|ask)'; then
    pass "TRIAGE an untestable S1 stops and asks the user"
else
    bad "TRIAGE has no escape hatch for an untestable S1"
fi
if printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'Lens A and Lens C.*out of scope'; then
    pass "TRIAGE names Lens A and Lens C as out of scope"
else
    bad "TRIAGE does not exclude Lens A and Lens C"
fi
STEP3=$(awk '/^### Step 3:/{on=1} /^### Step 4:/{on=0} on' "$SUBMIT")
printf '%s\n' "$STEP3" | grep -q 'finding-triage.md' \
    && pass "TRIAGE /submit Step 3 points to finding-triage.md" \
    || bad "TRIAGE /submit Step 3 does not point to finding-triage.md"
# Sentences wrap, so judge the STOP rule one paragraph at a time, not one line.
STEP3_PARAS=$(printf '%s\n' "$STEP3" | awk 'BEGIN{RS=""} {gsub(/\n/, " "); print}')
STOP_PARAS=$(printf '%s\n' "$STEP3_PARAS" | grep -E '\*\*[^*]*STOP')
if printf '%s\n' "$STOP_PARAS" | grep -Eqi 'code-review.*correctness|correctness.*code-review'; then
    bad "TRIAGE Step 3 still STOPs on any /code-review correctness finding"
else
    pass "TRIAGE Step 3 STOP no longer covers /code-review correctness findings"
fi
printf '%s\n' "$STOP_PARAS" | grep -q 'Lens A or Lens C' \
    && pass "TRIAGE Step 3 STOP names Lens A and Lens C blocking findings" \
    || bad "TRIAGE Step 3 STOP does not name Lens A and Lens C"
for f in "$SUBMIT" "$SKILLS/submit/references/pr_template.md"; do
    if grep -q '0 blocking findings' "$f"; then
        bad "TRIAGE $(basename "$f") Testing still reports only '0 blocking findings'"
    elif grep -Eqi 'confirmed findings fixed' "$f" && grep -Eqi 'false positives dropped' "$f"; then
        pass "TRIAGE $(basename "$f") Testing reports confirmed fixes and dropped false positives"
    else
        bad "TRIAGE $(basename "$f") Testing does not report confirmed fixes and false positives"
    fi
    TESTING_LINE=$(grep -Ei -A2 'confirmed findings fixed' "$f")
    if printf '%s\n' "$TESTING_LINE" | grep -qi 'severity' && printf '%s\n' "$TESTING_LINE" | grep -q 'S3'; then
        pass "TRIAGE $(basename "$f") Testing reports severity and S3 findings"
    else
        bad "TRIAGE $(basename "$f") Testing omits severity or S3 findings"
    fi
done
WORKFLOW="$SKILLS/WORKFLOW.md"
if grep -Eqi 'zero correctness findings|Its correctness findings block' "$WORKFLOW"; then
    bad "TRIAGE WORKFLOW.md still says every /code-review correctness finding blocks"
elif grep -q 'finding-triage.md' "$WORKFLOW"; then
    pass "TRIAGE WORKFLOW.md L5 and generic sweep defer to finding-triage.md"
else
    bad "TRIAGE WORKFLOW.md does not point to finding-triage.md"
fi
printf '%s\n' "$STEP3_PARAS" | grep -Eq 'Lens B blocking findings follow `finding-triage.md`' \
    && pass "TRIAGE Step 3 routes only Lens B blocking findings to triage" \
    || bad "TRIAGE Step 3 does not say which Lens B findings go to triage"
printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'Lens B.*findings that Lens B marks blocking' \
    && pass "TRIAGE scope limits Lens B to its blocking findings" \
    || bad "TRIAGE scope does not limit Lens B to its blocking findings"
# --- Claude Code 2.1.328: /code-review reports only bugs and CLAUDE.md violations, and tags
# each finding important, pre_existing or nit. Cleanups moved to /simplify, so nothing may
# still claim /code-review produces them, and triage must route on the severity tag.
for f in "$SUBMIT" "$WORKFLOW" "$TRIAGE"; do
    grep -Eqi 'simplification|efficiency' "$f" \
        && bad "CR2328 $(basename "$f") still says /code-review returns cleanup findings" \
        || pass "CR2328 $(basename "$f") no longer claims /code-review returns cleanups"
done
printf '%s\n' "$TRIAGE_TXT" | grep -q '`pre_existing`' && printf '%s\n' "$TRIAGE_TXT" | grep -q '`nit`' \
    && pass "CR2328 triage names pre_existing and nit findings as non-blocking" \
    || bad "CR2328 triage does not route pre_existing and nit findings"
printf '%s\n' "$TRIAGE_TXT" | grep -Eqi 'CLAUDE\.md violation' \
    && pass "CR2328 triage handles CLAUDE.md violation findings" \
    || bad "CR2328 triage drops CLAUDE.md violation findings"
awk '/^### references\//{on=1; next} /^#/{on=0} on' "$SUBMIT" | grep -q 'finding-triage.md' \
    && pass "TRIAGE /submit Resources lists finding-triage.md" \
    || bad "TRIAGE /submit Resources does not list finding-triage.md"


# --- Issue #63: every phase skill stays under its declared word ceiling ---
# The ceiling is declared as `max_words:` in the skill's own frontmatter. The
# measure is `wc -w` over the WHOLE file, frontmatter included; /retro's intake
# budget rule and this assertion must agree on that or the ceiling means nothing.
for s in $PHASE_SKILLS; do
    f="$SKILLS/$s/SKILL.md"
    [ -f "$f" ] || continue
    declared=$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} /^max_words:[[:space:]]*[0-9]+/{print $2}' "$f")
    if [ -z "$declared" ]; then
        bad "BUDGET $s declares no max_words in frontmatter"
        continue
    fi
    actual=$(wc -w < "$f" | tr -d ' ')
    if [ "$actual" -gt "$declared" ]; then
        bad "BUDGET $s is $actual words, over its declared ceiling of $declared"
    else
        pass "BUDGET $s $actual/$declared words"
    fi
done


# --- Phase closeout: layered, plain-language reports written for a PM ---
# The contract lives in WORKFLOW.md so skills point at it instead of each
# carrying its own copy of the old emoji-header template.
if grep -q '^## Phase closeout' "$SKILLS/WORKFLOW.md"; then
    pass "CLOSEOUT WORKFLOW.md defines the phase closeout contract"
else
    bad "CLOSEOUT WORKFLOW.md has no '## Phase closeout' section"
fi
if grep -rlq --include=SKILL.md '✅' "$SKILLS" 2>/dev/null; then
    bad "CLOSEOUT emoji status headers remain: $(grep -rl --include=SKILL.md '✅' "$SKILLS" | tr '\n' ' ')"
else
    pass "CLOSEOUT no emoji status headers in skills"
fi
for s in spec ready ui-design architecture implement dod submit; do
    if grep -q 'Phase closeout' "$SKILLS/$s/SKILL.md"; then
        pass "CLOSEOUT $s points at the contract"
    else
        bad "CLOSEOUT $s does not point at the phase closeout contract"
    fi
done
for s in spec ui-design implement submit; do
    if grep -q 'Tell me more' "$SKILLS/$s/SKILL.md"; then
        pass "CLOSEOUT $s gate offers Tell me more"
    else
        bad "CLOSEOUT $s gate has no Tell me more option"
    fi
done
if grep -q 'Merged and deployed' "$SKILLS/submit/SKILL.md"; then
    bad "CLOSEOUT /submit still claims a deploy it does not perform"
else
    pass "CLOSEOUT /submit does not claim a deploy"
fi

# --- Tests follow acceptance criteria, not plan tasks ---
# A test per plan task pins internals and answers neither "did the spec work" nor
# "did it break anything". Reverting the Step 7 rewrite flips these to FAIL.

STEP7="$(awk '/^### Step 7/{on=1} /^### Step 8/{on=0} on' "$IMPL")"
if echo "$STEP7" | grep -q 'failing test for the first task'; then
    bad "TDD Step 7 still writes a test per plan task"
else
    pass "TDD Step 7 does not write a test per plan task"
fi
echo "$STEP7" | grep -qi 'acceptance criterion' \
    && pass "TDD Step 7 drives each cycle from an acceptance criterion" \
    || bad "TDD Step 7 does not drive cycles from acceptance criteria"
echo "$STEP7" | grep -qi 'fails without the fix' \
    && pass "TDD Step 7 requires a regression test per bug fix" \
    || bad "TDD Step 7 has no regression test rule for bug fixes"
echo "$STEP7" | grep -qi 'pinpoint' \
    && pass "TDD Step 7 limits internal tests to what the criterion test cannot pinpoint" \
    || bad "TDD Step 7 does not limit internal tests"
if grep -q 'For each task: the test to write first' "$IMPL"; then
    bad "TDD /implement plan still asks for a test per task"
else
    pass "TDD /implement plan does not ask for a test per task"
fi
awk '/^\*\*L3 /{on=1} /^\*\*L5 /{on=0} on' "$SKILLS/WORKFLOW.md" | grep -qi 'acceptance criterion' \
    && pass "TDD WORKFLOW.md L3 is triggered by acceptance criteria" \
    || bad "TDD WORKFLOW.md L3 is still triggered by plan tasks"

# --- One suite run per issue, no nested acceptance tests ---
# The suite ran in /implement, /verify, inside the gate, and again at /submit, and gates
# nested other gates. Reverting the rules flips these to FAIL.

READY="$SKILLS/ready/SKILL.md"
grep -q 'Regression sweep' "$READY" \
    && pass "SUITE /ready moves stays-green criteria to a regression sweep" \
    || bad "SUITE /ready still accepts stays-green criteria"
grep -q "never another issue's acceptance test" "$READY" \
    && pass "SUITE /ready forbids nested acceptance tests" \
    || bad "SUITE /ready allows an acceptance test to nest others"
STEP4="$(awk '/^### Step 4/{on=1} /^### Step 5/{on=0} on' "$SUBMIT")"
echo "$STEP4" | grep -q 'Re-run only when a committee fix changed non-test' \
    && pass "SUITE /submit re-runs the suite only after a code fix" \
    || bad "SUITE /submit re-runs the suite unconditionally"
echo "$STEP4" | grep -qi 'regression sweep' \
    && pass "SUITE /submit runs the regression sweep once" \
    || bad "SUITE /submit has no regression sweep"
if awk '/^### Step 7/{on=1} /^### Step 8/{on=0} on' "$IMPL" | grep -q 'Run the unit suite'; then
    bad "SUITE /implement Step 7 still runs the whole suite per criterion"
else
    pass "SUITE /implement Step 7 runs only the touched code's tests"
fi

# --- DoD skill name: no collision with Claude Code's built-in /verify ---
# An unprefixed /verify resolves to the bundled runtime-verification skill, not
# dev-jawn's DoD runner, so the DoD skill is named dod and nothing points at verify.
[ -d "$SKILLS/verify" ] \
    && bad "DOD skills/verify still exists; it collides with the built-in /verify" \
    || pass "DOD no skills/verify directory"
grep -q '^name: dod$' "$SKILLS/dod/SKILL.md" 2>/dev/null \
    && pass "DOD skill frontmatter is name: dod" \
    || bad "DOD skills/dod/SKILL.md missing or not named dod"
VERIFY_REFS="$(grep -rnE '(^|[^a-z-])/verify([^a-z-]|$)|skill="verify"|skills/verify|^name: verify' \
    "$PLUGIN" README.md 2>/dev/null)"
if [ -n "$VERIFY_REFS" ]; then
    bad "DOD references to the verify skill remain:"
    printf '%s\n' "$VERIFY_REFS"
else
    pass "DOD no references to the verify skill in $PLUGIN or README.md"
fi

# --- Autopilot: one hands-off run, one stop at the end ---
# The #942 session stalled ten times for questions whose recommended answer was taken every
# time. The autopilot label plus the /autopilot driver take the recommended option at each gate,
# log it, and stop once at the open PR. Reverting any piece flips its check to FAIL.

AUTO="$SKILLS/autopilot/SKILL.md"
AUTOSEC="$(awk '/^## Autopilot/{on=1;next} /^## /{on=0} on' "$SKILLS/WORKFLOW.md")"
grep -q '^ *"autopilot|' "$PLUGIN/scripts/setup_labels.sh" \
    && pass "AUTO setup_labels.sh defines the autopilot label" \
    || bad "AUTO setup_labels.sh has no autopilot label"
grep -q '^name: autopilot$' "$AUTO" 2>/dev/null \
    && pass "AUTO autopilot skill frontmatter is name: autopilot" \
    || bad "AUTO skills/autopilot/SKILL.md missing or misnamed"
[ "$(grep -c 'ABOUTME:' "$AUTO" 2>/dev/null || echo 0)" -ge 2 ] \
    && pass "AUTO autopilot skill carries the ABOUTME header" \
    || bad "AUTO autopilot skill lacks the two-line ABOUTME header"
[ -n "$AUTOSEC" ] \
    && pass "AUTO WORKFLOW.md has an Autopilot section" \
    || bad "AUTO WORKFLOW.md has no Autopilot section"
echo "$AUTOSEC" | grep -q 'Recommended' && echo "$AUTOSEC" | grep -q 'DECISION:' \
    && pass "AUTO gate rule takes the recommended option and logs a DECISION comment" \
    || bad "AUTO gate rule does not take Recommended and log DECISION"
echo "$AUTOSEC" | grep -qi 'merge' \
    && pass "AUTO gate rule keeps the merge as the one human stop" \
    || bad "AUTO gate rule does not keep merge human"
echo "$AUTOSEC" | grep -qi 'weaken' && echo "$AUTOSEC" | grep -qi 'acceptance test' \
    && pass "AUTO gate rule still forbids weakening assertions and editing the acceptance test" \
    || bad "AUTO gate rule lost the test-integrity limits"
echo "$AUTOSEC" | grep -qi 'manual' \
    && pass "AUTO gate rule defers manual criteria to the final report" \
    || bad "AUTO gate rule says nothing about manual criteria"
for s in spec ui-design implement dod; do
    grep -q 'Autopilot' "$SKILLS/$s/SKILL.md" \
        && pass "AUTO $s points at the Autopilot rule" \
        || bad "AUTO $s has no pointer to the Autopilot rule"
done
grep -q '/autopilot' "$HOOK" \
    && pass "AUTO workflow hook routes autopilot-labeled issues to /autopilot" \
    || bad "AUTO workflow hook does not mention /autopilot"
awk '/^# Testing/{on=1;next} /^#/{on=0} on' CLAUDE.md | grep -qi 'autopilot' \
    && pass "AUTO CLAUDE.md Testing carries the autopilot exception" \
    || bad "AUTO CLAUDE.md Testing has no autopilot exception"

# --- #156: autopilot is spec -> dev questions -> slices -> build/check/merge per slice ---
# Plain claude -p matched or beat the stage pipeline on testbed #3, #4 and periplus #1333 at
# a third or less of the tokens. Autopilot keeps the spec and an independent check, nothing between.
grep -Eq 'dev-jawn:(ready|architecture|dod|submit|implement)|/ready|/architecture|/dod|/submit|/implement|stage:' "$AUTO" \
    && bad "A156 autopilot still drives the stage pipeline (/ready, /architecture, /dod, /submit, /implement or stage:)" \
    || pass "A156 autopilot drives no stage-pipeline phase"
grep -q 'WORKFLOW.md' "$AUTO" \
    && bad "A156 autopilot depends on WORKFLOW.md instead of carrying its own contract" \
    || pass "A156 autopilot is self-contained"
DQ="$PLUGIN/agents/dev-questions.md"
grep -q 'dev-jawn:dev-questions' "$AUTO" && [ -f "$DQ" ] \
    && pass "A156 autopilot dispatches the dev-questions agent" \
    || bad "A156 autopilot has no dev-questions agent step"
grep -Eq '^tools: *Read, *Grep, *Glob *$' "$DQ" 2>/dev/null \
    && pass "A156 dev-questions agent is read-only (Read, Grep, Glob)" \
    || bad "A156 dev-questions agent can write or run commands"
grep -q 'dev-jawn:acceptance-criteria-reviewer' "$AUTO" && grep -qi 'one round' "$AUTO" \
    && pass "A156 a fresh checker reviews each slice, one round back to the builder" \
    || bad "A156 no checker step with a one-round cap"
grep -qi 'try after it merges' "$AUTO" \
    && pass "A156 every slice names what Joe can try after it merges" \
    || bad "A156 slices do not name what Joe can try after merge"
grep -qi 'only after .* merged' "$AUTO" \
    && pass "A156 the next slice starts only after the previous PR merged" \
    || bad "A156 slices can start before the previous one merged"
grep -qi 'how to test' "$AUTO" \
    && pass "A156 each slice stops with how to test each criterion" \
    || bad "A156 slice stop carries no per-criterion test steps"

DOD="$SKILLS/dod/SKILL.md"
grep -q 'PASS-pending-manual' "$DOD" && grep -q 'deferred` criteria remain under autopilot → `route=/submit`' "$DOD" \
    && pass "AUTO /dod routes deferred manual criteria to /submit as PASS-pending-manual" \
    || bad "AUTO /dod has no PASS-pending-manual route for deferred manual criteria"
grep -q 'PASS-pending-manual' "$SUBMIT" \
    && pass "AUTO /submit accepts PASS-pending-manual" \
    || bad "AUTO /submit does not accept PASS-pending-manual"

# --- /spec Step 4 points at the label taxonomy instead of copying it ---
# The value/effort/gate meanings lived in three places (setup_labels.sh, README, /spec) and
# drifted. Consolidating freed the word budget the duplicate search below needed.
SPEC_STEP4="$(awk '/^### Step 4/{on=1} /^### Step 5/{on=0} on' "$SKILLS/spec/SKILL.md")"
echo "$SPEC_STEP4" | grep -q '^|' \
    && bad "CONSOLIDATE /spec Step 4 still copies the label tables" \
    || pass "CONSOLIDATE /spec Step 4 carries no label tables"
echo "$SPEC_STEP4" | grep -q 'setup_labels.sh' \
    && pass "CONSOLIDATE /spec Step 4 points at setup_labels.sh for label meanings" \
    || bad "CONSOLIDATE /spec Step 4 does not point at setup_labels.sh"

# --- /spec searches existing issues before filing an idea ---
# Under autopilot no human is there to say "there's already a ticket".
SPEC_STEP1="$(awk '/^### Step 1/{on=1} /^### Step 2/{on=0} on' "$SKILLS/spec/SKILL.md")"
echo "$SPEC_STEP1" | grep -q 'gh issue list' && echo "$SPEC_STEP1" | grep -q -- '--search' \
    && pass "DUPES /spec Step 1 searches existing issues" \
    || bad "DUPES /spec Step 1 does not search existing issues"
echo "$SPEC_STEP1" | grep -q -- '--state all' \
    && pass "DUPES /spec Step 1 searches closed issues too" \
    || bad "DUPES /spec Step 1 skips closed issues"

# --- A visual [manual] criterion's proxy measures the pixels, not the data behind them ---
# #942: the Moon's size and orbit proxies passed while it rendered as a black 7 px dot.
grep -q 'rendered pixels' "$READY" \
    && pass "PROXY /ready requires a visual proxy to measure rendered pixels" \
    || bad "PROXY /ready lets a visual criterion's proxy check only the model data"

# --- /architecture proves every numeric criterion is reachable before filing ---
# #942: a moonrise criterion could never pass in the existing spin/orbit frame, found mid-build.
awk '/^## Step 4/{on=1} /^## Step 5/{on=0} on' "$SKILLS/architecture/SKILL.md" | grep -qi 'reachable' \
    && pass "FEAS /architecture checks numeric criteria are reachable" \
    || bad "FEAS /architecture has no reachability check"

# --- /architecture runs its design in a fresh agent pinned to Opus ---
# A fork inherits the session model, so only an agent definition can pin the architect's model.
ARCH_AGENT="$PLUGIN/agents/architect.md"
[ -f "$ARCH_AGENT" ] \
    && pass "ARCH architect agent definition exists" \
    || bad "ARCH no agents/architect.md"
grep -qx 'model: opus' "$ARCH_AGENT" 2>/dev/null \
    && pass "ARCH architect agent pins model: opus" \
    || bad "ARCH architect agent does not pin model: opus"
grep -qi 'fable' "$ARCH_AGENT" "$SKILLS/architecture/SKILL.md" "$SKILLS/WORKFLOW.md" 2>/dev/null \
    && bad "ARCH architect still references Fable" \
    || pass "ARCH architect no longer references Fable"
grep -qi 'advisor' "$ARCH_AGENT" 2>/dev/null \
    && pass "ARCH architect agent says to use the advisor when needed" \
    || bad "ARCH architect agent does not mention the advisor"
grep -q '^effort:' "$ARCH_AGENT" 2>/dev/null \
    && bad "ARCH architect agent carries effort:, which stops it registering (#56)" \
    || pass "ARCH architect agent has no effort: key"
grep -q '^tools:' "$ARCH_AGENT" 2>/dev/null \
    && bad "ARCH architect agent restricts tools, which can drop the Skill tool it needs" \
    || pass "ARCH architect agent inherits tools, Skill included"
awk '/^## Step 3/{on=1} /^## Step 4/{on=0} on' "$SKILLS/architecture/SKILL.md" | grep -q 'dev-jawn:architect' \
    && pass "ARCH /architecture Step 3 dispatches dev-jawn:architect" \
    || bad "ARCH /architecture Step 3 does not dispatch dev-jawn:architect"

# --- A domain architect skill is optional: a missing one runs the agent without it ---
# The skills live outside the plugin, so a config dir without them must not stop /architecture.
ARCH_STEP3=$(awk '/^## Step 3/{on=1} /^## Step 4/{on=0} on' "$SKILLS/architecture/SKILL.md")
echo "$ARCH_STEP3" | grep -qi 'optional' \
    && pass "OPTARCH /architecture Step 3 marks domain architect skills optional" \
    || bad "OPTARCH /architecture Step 3 does not mark domain architect skills optional"
echo "$ARCH_STEP3" | grep -Eqi 'not installed counts as `?unknown' \
    && bad "OPTARCH a missing architect skill still counts as unknown and asks the user" \
    || pass "OPTARCH a missing architect skill does not route to unknown"
grep -q 'architect skill `none`' "$ARCH_AGENT" 2>/dev/null \
    && pass "OPTARCH architect agent accepts architect skill none" \
    || bad "OPTARCH architect agent has no path for architect skill none"

# --- Issue #140: the architect decides, /implement measures ---
# periplus #1273's architect spent 42 of 53 minutes on 10 probes; one settled the decision.
ARCH_FLAT=$(tr '\n' ' ' < "$ARCH_AGENT" | tr -s ' ')
ARCH_STEP4=$(awk '/^## Step 4/{on=1} /^## Step 5/{on=0} on' "$SKILLS/architecture/SKILL.md")
grep -Eqi 'probe must name the decision' <<< "$ARCH_FLAT" \
    && pass "PROBE AC1 a probe names the decision it settles" \
    || bad "PROBE AC1 architect agent does not require a probe to name its decision"
grep -Eqi 'existing code only' <<< "$ARCH_FLAT" \
    && pass "PROBE AC1 probes measure existing code only" \
    || bad "PROBE AC1 architect agent lets probes run beyond existing code"
grep -Eqi 'never prototype' <<< "$ARCH_FLAT" && grep -Eqi 'fixture' <<< "$ARCH_FLAT" \
    && pass "PROBE AC1 never prototype the design or tune fixtures" \
    || bad "PROBE AC1 architect agent does not forbid prototyping and fixture tuning"
grep -Eqi 'scratch probe of the change is allowed' <<< "$ARCH_FLAT" \
    && bad "PROBE AC1 open-ended probe permission is still there" \
    || pass "PROBE AC1 open-ended probe permission removed"
grep -Eqi 'at most 2 probe runs' <<< "$ARCH_FLAT" \
    && pass "PROBE AC2 probe runs capped at 2" \
    || bad "PROBE AC2 architect agent has no probe cap"
grep -Eqi 'one scratch worktree' <<< "$ARCH_FLAT" \
    && pass "PROBE AC2 one scratch worktree per run" \
    || bad "PROBE AC2 architect agent does not hold to one scratch worktree"
# Subagents have no advisor tool (0 calls in 62 architect runs), so the gate is a self-check.
grep -Eqi 'decide without it' <<< "$ARCH_FLAT" \
    && pass "PROBE AC2 each probe must be able to change the decision" \
    || bad "PROBE AC2 architect agent runs probes that cannot change the decision"
grep -Eqi 'purpose and (how long|duration)' <<< "$ARCH_FLAT" \
    && pass "PROBE AC3 reply lists each probe's purpose and duration" \
    || bad "PROBE AC3 reply does not report probe purpose and duration"
grep -Eqi '2,000 words' <<< "$ARCH_FLAT" \
    && pass "PROBE AC3 notes capped at 2,000 words" \
    || bad "PROBE AC3 architect agent has no notes word cap"
echo "$ARCH_STEP4" | grep -q '### Unproven' \
    && pass "PROBE AC4 Step 4 has the Unproven outlet" \
    || bad "PROBE AC4 Step 4 has no ### Unproven outlet"
echo "$ARCH_STEP4" | grep -Eqi 'calculat.*then.*probe' \
    && pass "PROBE AC4 Step 4 orders calculation before probe" \
    || bad "PROBE AC4 Step 4 does not order evidence by cost"
echo "$ARCH_STEP4" | grep -Eqi 'scratch version of the change' \
    && bad "PROBE AC4 Step 4 still invites a scratch version of the change" \
    || pass "PROBE AC4 Step 4 no longer invites a prototype"
grep -Eqi 'Unproven.*first cycle|first cycle.*Unproven' "$SKILLS/implement/SKILL.md" \
    && pass "PROBE AC5 /implement builds Unproven checks first" \
    || bad "PROBE AC5 /implement does not schedule Unproven entries"
grep -Eqi 'Unproven.*(/spec|contradiction)' "$SKILLS/implement/SKILL.md" \
    && pass "PROBE AC5 a failing Unproven check routes to /spec" \
    || bad "PROBE AC5 /implement does not route a failing Unproven check"
echo "$ARCH_STEP3" | grep -Eqi 'brief is (this|the) template' \
    && pass "PROBE AC6 Step 3 holds the brief to its template" \
    || bad "PROBE AC6 Step 3 lets the brief grow past its template"

# --- Issue #142: the architect's hand-off has a fixed layout and Step 5 verifies the filing ---
# #137's filing extracted only a header line and still routed to stage:build.
ARCH_STEP5=$(awk '/^## Step 5/{on=1} /^## Step 6/{on=0} on' "$SKILLS/architecture/SKILL.md" | tr '\n' ' ' | tr -s ' ')
grep -Eqi 'first line.{0,40}ARCHITECT RESULT|ARCHITECT RESULT.{0,40}first line' <<< "$ARCH_FLAT" \
    && pass "HANDOFF AC1 ARCHITECT RESULT is the first line" \
    || bad "HANDOFF AC1 reply does not fix ARCHITECT RESULT to the first line"
grep -Eqi 'Probes:.{0,40}last line|last line.{0,40}Probes:' <<< "$ARCH_FLAT" \
    && pass "HANDOFF AC1 Probes: is the last line" \
    || bad "HANDOFF AC1 reply does not fix Probes: to the last line"
grep -Eqi 'no `## Technical Notes` heading' <<< "$ARCH_FLAT" \
    && pass "HANDOFF AC1 notes carry no Technical Notes heading of their own" \
    || bad "HANDOFF AC1 notes may carry their own Technical Notes heading"
grep -Eqi 'between the first and last line' <<< "$ARCH_STEP5" \
    && pass "HANDOFF AC2 Step 5 files only the lines between first and last" \
    || bad "HANDOFF AC2 Step 5 files the whole reply"
grep -Eqi 'Probes:.{0,80}ARCH VERDICT|ARCH VERDICT.{0,80}Probes:' <<< "$ARCH_STEP5" \
    && pass "HANDOFF AC2 Probes: line goes in the verdict comment" \
    || bad "HANDOFF AC2 Probes: line has no home in Step 5"
grep -Eqi 're-read the issue' <<< "$ARCH_STEP5" \
    && pass "HANDOFF AC3 Step 5 re-reads the issue after filing" \
    || bad "HANDOFF AC3 Step 5 does not verify the filing"
grep -Eqi 'label unchanged' <<< "$ARCH_STEP5" \
    && pass "HANDOFF AC3 a missing filing stops with the label unchanged" \
    || bad "HANDOFF AC3 a missing filing can still route to stage:build"

# --- Issue #147: the architect reads the repo's own architecture rules ---
# Step 2 read CLAUDE.md only for stack and protected files; ADRs and STANDARDS.md never reached the architect.
ARCH_STEP2=$(awk '/^## Step 2/{on=1} /^## Step 3/{on=0} on' "$SKILLS/architecture/SKILL.md" | tr '\n' ' ' | tr -s ' ')
ARCH_RULES=$(awk '/^## Rules/{on=1} /^## Your reply/{on=0} on' "$ARCH_AGENT" | tr '\n' ' ' | tr -s ' ')
ARCH_INPUTS=$(awk '/^## Your inputs/{on=1} /^## What you do/{on=0} on' "$ARCH_AGENT" | tr '\n' ' ' | tr -s ' ')
ARCH_REPLY=$(awk '/^## Your reply/{on=1} on' "$ARCH_AGENT")
ARCH_STEP4_FLAT=$(echo "$ARCH_STEP4" | tr '\n' ' ' | tr -s ' ')
# #149 replaced #147's path search: rules come only from dev-jawn-rules.md.
grep -qF 'dev-jawn-rules.md' <<< "$ARCH_STEP2" \
    && pass "RULES AC1 Step 2 reads dev-jawn-rules.md" \
    || bad "RULES AC1 Step 2 does not read dev-jawn-rules.md"
for doc in 'docs/adr' 'ARCHITECTURE.md' 'STANDARDS.md' 'CONTRIBUTING.md'; do
    grep -qF "$doc" <<< "$ARCH_STEP2" \
        && bad "RULES AC1 Step 2 still searches for $doc" \
        || pass "RULES AC1 Step 2 no longer guesses $doc"
done
grep -qF 'none found' <<< "$ARCH_STEP2" \
    && pass "RULES AC2 Step 2 records none found without the file" \
    || bad "RULES AC2 Step 2 has no none-found path"
RULES_TEMPLATE="$SKILLS/architecture/references/dev-jawn-rules.template.md"
grep -qF 'dev-jawn-rules.template.md' "$SKILLS/architecture/SKILL.md" \
    && pass "RULES AC2 /architecture points at the template" \
    || bad "RULES AC2 /architecture never suggests the template"
for sec in MUST SHOULD DECISIONS HISTORY; do
    grep -q "^## $sec\$" "$RULES_TEMPLATE" 2>/dev/null \
        && pass "RULES AC3 template has ## $sec" \
        || bad "RULES AC3 template lacks ## $sec"
done
grep -qF '### Repo rule deviations' <<< "$ARCH_STEP4_FLAT" && grep -qF '### Repo rule deviations' "$ARCH_AGENT" \
    && pass "RULES AC4 SHOULD breaks go under Repo rule deviations" \
    || bad "RULES AC4 no Repo rule deviations section"
grep -Eq 'MUST.{0,120}Repo rule exceptions|Repo rule exceptions.{0,120}MUST' <<< "$ARCH_STEP4_FLAT" \
    && pass "RULES AC4 only MUST breaks are exceptions" \
    || bad "RULES AC4 exceptions not limited to MUST"
grep -Eq 'HISTORY.{0,80}never' <<< "$ARCH_STEP2 $ARCH_RULES" \
    && pass "RULES AC4 HISTORY is never a rule" \
    || bad "RULES AC4 HISTORY may be read as rules"
grep -Eq 'MUST.{0,40}SHOULD' <<< "$ARCH_INPUTS" \
    && pass "RULES AC5 architect inputs carry rule levels" \
    || bad "RULES AC5 architect inputs carry no rule levels"
echo "$ARCH_STEP3" | grep -q '^Repo rules' \
    && pass "RULES AC2 Step 3 template carries the repo rules" \
    || bad "RULES AC2 Step 3 template has no repo rules slot"
grep -Eqi 'architecture rules' <<< "$ARCH_INPUTS" \
    && pass "RULES AC2 architect inputs include the repo's architecture rules" \
    || bad "RULES AC2 architect inputs omit the repo's architecture rules"
grep -Eqi 'repo rules outrank' <<< "$ARCH_RULES" \
    && pass "RULES AC3 repo rules outrank every architect skill's defaults" \
    || bad "RULES AC3 architect Rules do not rank repo rules over the skill"
grep -qF '### Repo rules followed' <<< "$ARCH_REPLY" \
    && pass "RULES AC4 architect reply includes Repo rules followed" \
    || bad "RULES AC4 architect reply omits Repo rules followed"
grep -qF '### Repo rules followed' <<< "$ARCH_STEP4_FLAT" && grep -qF 'none found' <<< "$ARCH_STEP4_FLAT" \
    && pass "RULES AC4 Step 4 requires Repo rules followed or none found" \
    || bad "RULES AC4 Step 4 does not require Repo rules followed"
grep -qF '### Repo rule exceptions' <<< "$ARCH_STEP4_FLAT" && grep -Eqi 'never break one silently' <<< "$ARCH_STEP4_FLAT" \
    && pass "RULES AC5 Step 4 records rule breaks under Repo rule exceptions" \
    || bad "RULES AC5 Step 4 lets a rule break pass silently"
grep -Eq 'Repo rule exceptions.{0,200}route=stage:human' <<< "$ARCH_STEP5" \
    && pass "RULES AC5 Step 5 routes a rule exception to stage:human" \
    || bad "RULES AC5 Step 5 does not route a rule exception to stage:human"
grep -Eq 'route=stage:human.{0,200}`stage:build` as the return state' <<< "$ARCH_STEP5" \
    && pass "RULES AC5 the rule exception returns to stage:build on sign-off" \
    || bad "RULES AC5 the rule exception names no return state"
grep -A4 '^  - `stage:human` →' "$SKILLS/spec/SKILL.md" | grep -q 'route=stage:build' \
    && pass "RULES AC5 /spec resumes stage:human into stage:build" \
    || bad "RULES AC5 /spec cannot resume stage:human into stage:build"
WF_ARCH=$(grep -A1 '^- `stage:architecture`: owner' "$SKILLS/WORKFLOW.md" | tr '\n' ' ')
WF_HUMAN=$(grep -A2 '^- `stage:human`: owner' "$SKILLS/WORKFLOW.md" | tr '\n' ' ')
grep -q 'stage:human' <<< "$WF_ARCH" \
    && pass "RULES AC5 WORKFLOW lets stage:architecture go to stage:human" \
    || bad "RULES AC5 WORKFLOW has no stage:architecture to stage:human transition"
grep -q 'stage:build' <<< "$WF_HUMAN" \
    && pass "RULES AC5 WORKFLOW lets stage:human return to stage:build" \
    || bad "RULES AC5 WORKFLOW has no stage:human to stage:build transition"
DJ_VERSION=$(jq -r .version "$PLUGIN/.claude-plugin/plugin.json")
[ "$(printf '%s\n%s\n' 1.17.0 "$DJ_VERSION" | sort -V | tail -1)" != "1.17.0" ] \
    && pass "RULES AC6 dev-jawn version bumped past 1.17.0 ($DJ_VERSION)" \
    || bad "RULES AC6 dev-jawn version not bumped ($DJ_VERSION)"

# #139: Playwright MCP writes snapshots to .playwright-mcp/ in the working directory.
UIDESIGN_STEP4=$(awk '/^### Step 4:/{f=1} /^### Step 5:/{f=0} f' "$SKILLS/ui-design/SKILL.md")
grep -Eq 'rm -rf[^`]*\.playwright-mcp' <<< "$UIDESIGN_STEP4" \
    && pass "PWMCP /ui-design Step 4 removes .playwright-mcp/ before committing" \
    || bad "PWMCP /ui-design Step 4 leaves .playwright-mcp/ behind"
[ "$(printf '%s\n%s\n' 1.18.0 "$DJ_VERSION" | sort -V | tail -1)" != "1.18.0" ] \
    && pass "PWMCP dev-jawn version bumped past 1.18.0 ($DJ_VERSION)" \
    || bad "PWMCP dev-jawn version not bumped ($DJ_VERSION)"

echo
if [ "$fail" -eq 0 ]; then
    echo "RESULT: PASS — dev-jawn shell invariants hold."
    echo "Remember the [manual] runtime checks: enable dev-jawn with zero ~/.claude/skills symlinks,"
    echo "confirm the 10 skill commands resolve (AC1), the policy is in context (AC3), then disable and"
    echo "confirm the policy AND commands are gone (AC4)."
else
    echo "RESULT: FAIL — dev-jawn not yet shipped (expected before implementation)."
fi
exit "$fail"
