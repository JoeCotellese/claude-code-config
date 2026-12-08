---
name: autopilot
max_words: 725
effort: high
description: "Hands-off build of a specced issue: a developer's questions first, then per slice a fresh build agent, a fresh checker, a PR, and a stop for the user to test and merge. Invoke with `/autopilot #<issue>`, or when the user says 'autopilot #N', 'run this hands-off', 'build it and show me at the end'. Needs an issue with Given/When/Then acceptance criteria; write those with /spec first."
---

<!-- ABOUTME: Driver for a hands-off dev-jawn build: dev questions, slices, then build, check and merge per slice. -->
<!-- ABOUTME: The main session only dispatches fresh agents and talks to the user; the agents do the work. -->

# Autopilot

The main session dispatches agents and talks to the user. Each slice gets a fresh builder,
so no turn re-sends earlier slices' tokens, and a checker that did not write the code. Fetch the issue once (`gh issue view <N> --json number,title,body,comments`)
and paste the body into every agent prompt.

## Step 1: Check the input

- `#N` with Given/When/Then acceptance criteria: `gh issue edit <N> --add-label autopilot`.
  If the label is missing, create it from `${CLAUDE_PLUGIN_ROOT}/scripts/setup_labels.sh`.
- A description, or an issue without testable criteria: stop and say to run `dev-jawn:spec`
  first. Autopilot builds specs; it does not write them.

## Step 2: Dev questions

Dispatch `dev-jawn:dev-questions` with the issue body. It reads the spec and the code and
returns questions, concerns and a slice proposal. It cannot write files or run commands.

- No questions, no concerns, one slice: go to Step 4 without stopping.
- Otherwise stop. List the questions with the agent's recommended answers, and the concerns.
  When the user answers, post questions and answers as one issue comment.

## Step 3: Slices (only when more than one)

From the agent's proposal, draft each slice: a title, its acceptance criteria, and
"Try after it merges: <what the user can do>". A slice that cannot name one merges into a
neighbor. Show the list and stop for approval. Then file each slice as an issue in build
order (`gh issue create`, body links the parent, label `autopilot`).

## Step 4: Per slice

Slice N+1 starts only after slice N's PR is merged.

1. **Build.** Dispatch one fresh `general-purpose` agent with the slice body, the answered
   questions, and this contract:
   - Branch `feature/<N>-<slug>` from current `origin/main`.
   - Read `dev-jawn-rules.md` at the repo root, if present, and follow it.
   - Test first. Every acceptance criterion has a passing test; suite and lint are clean.
   - Never weaken an assertion or delete a test. An existing test the change makes false:
     stop and report the test, its check, and why.
   - A choice you would have asked about: decide, post
     `DECISION: #<N> <choice> why=<one line>` on the issue, continue.
   - Something that should not be built as asked: stop and explain instead.
   - Push and open a PR against main with `Closes #<N>`. Reply with the PR URL, each
     criterion's test, any criterion you could not observe (it needs a window, a device or
     a person) with the closest evidence you captured, and every DECISION.
2. **Check.** Dispatch `dev-jawn:acceptance-criteria-reviewer` with the issue number, the
   criteria verbatim and `gh pr diff <PR>`. On `BLOCKING: 0`, go on. Otherwise send the
   findings back to the builder for one round, then check once more. Still blocking: stop
   and report the findings.
3. **Stop.** Report, numbered:
   1. The PR link and what the user can now do.
   2. How to test each criterion: the command or screen, and what to expect. `open` the
      screenshots or captures the builder made.
   3. Every DECISION, one line each.
   4. What the next slice builds, if any.

   End with a typed stop, not AskUserQuestion: "Reply `merge`, or tell me what to change."
4. **Merge.** On `merge`: `gh pr merge <PR> --squash --delete-branch` unless
   `dev-jawn-rules.md` says otherwise, then start the next slice. Feedback instead: send it
   to the builder, check again, and stop again.

## What else stops the run

A builder or checker stop, and anything that would destroy data or touch production.

## Success Condition

The transcript shows the dev-questions agent, then per slice one build agent, one checker,
a PR and a stop with per-criterion test steps. No AskUserQuestion. Step 2 changed no file
or branch.
