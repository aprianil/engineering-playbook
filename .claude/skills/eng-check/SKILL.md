---
name: eng-check
description: Review code before shipping, OR gate an open PR for merge. Use when asked to review code, audit a diff, check a change against project conventions, determine if something is ready to ship, or decide whether an open PR is mergeable. Three entry points. Local-diff (default; architecture lens, plus correctness, security, type safety and performance when no PR review bot owns them; reads a slice map and reviews slice by slice). Range (`/eng-check <sha>..<sha>`, one commit range, e.g. a risk slice mid-build, always with the correctness checklist). PR-gate (`/eng-check <PR#>`, merge call against the review bot's findings, or a fresh review when the project has no bot). Spawns a fresh sub-agent so the reviewer has no build-session bias.
disable-model-invocation: false
allowed-tools: Read, Write, Glob, Grep, Bash, Agent
---

Review code against the project's principles. A fresh sub-agent does the review: whoever wrote the code doesn't judge it.

**Parse args first.** An argument containing `..` is a commit range: range mode. A number is a PR: PR-gate mode. No args: local-diff mode. `deep` alongside any of these turns on two-reviewer mode.

**Who owns correctness.** CLAUDE.md / AGENTS.md may declare an automated PR review bot that owns correctness, security, type safety and performance. With a bot, local mode stays architecture-only (double coverage breeds noise). With none, local mode also runs the correctness lens; nothing else will. Range mode always runs it, because it runs mid-build before any bot has seen the code.

---

## Local-diff mode (default) and range mode

1. Read CLAUDE.md / AGENTS.md (review bot, severity rubric, commit convention, what's safety-critical).
2. Get the diff: against the merge base with the base branch, or in range mode `git diff <sha>..<sha>` and its log only.
3. On a fix branch (`fix/`, `hotfix/`, `bug/`, `followup/`) the bug is the spec. Otherwise read the feature's spec in `specs/` if one exists.
4. **Slice map (local mode).** If the spec has `#### Slice N:` headings or the PR body has a slice map, map each slice to its commit range. The reviewer goes slice by slice, then the whole diff. A large diff read one capability at a time is reviewable; read as one blob it hides which slice a problem belongs to.
5. **Diff-relevant context:** matching entries from `docs/solutions/` (by tag or path) and any checklist CLAUDE.md / AGENTS.md names for the layers the diff touches.
6. **Spawn one review sub-agent** with: the relevant CLAUDE.md / AGENTS.md sections, the diff and changed paths, the spec's acceptance criteria, `### Outcome`, `### Performance architecture` and `### Deviations`, the slice map, the step 5 context, whether a bot owns correctness, and the review instructions below. Pass everything inline so it doesn't re-read CLAUDE.md or re-explore.

   **Two-reviewer mode** runs only when the user passes `deep` or the diff is safety-critical (whatever the project marks so, e.g. code that can type into, close, or restart what the user is running). It *is* the second independent review safety-critical code needs, run in parallel. Spawn two fresh reviewers in one message with the same package, on models from different families, neither seeing the other. A finding both raise is the strongest signal. Add an agreement map to the report.
7. **Lead judgment.** Don't forward the reviewer's list as is. You hold the constraints, what was tried, and what a later slice covers. Sort every finding:
   - **Act on:** real correctness, security or maintainability problems given the goal. These block. More than 5 usually means the filter is too loose.
   - **Consider:** legitimate, unclear it beats the cost now. Name the trade-off.
   - **Noted:** valid, not actionable now.
   - **Dismissed:** wrong, a style preference, or missing context. One-line reason each.

   Filter out unreachable hypotheticals (trace the call site first), "I'd have done it differently" with no concrete problem, premature abstraction, and flags on patterns the rest of the codebase uses. Keep anything both reviewers raised.

   **When this session wrote the code**, the builder can't overrule its own reviewer: dismiss only with a cited fact the reviewer couldn't see (a constraint, a spec line, a later slice's commit), and never move a correctness or security finding out of Act on without tracing the path and showing the trace. The Dismissed list always ships in the report, so the user can see what got rejected and overrule it.

   **Report:** verdict line, the four buckets (each finding keeps its blocker / important / nit label and slice tag), the agreement map in two-reviewer mode, the reviewer's line on what the code does well. **Local mode** ends with `eng-check: <verdict> @ <short-sha>`, the HEAD reviewed. Once no blockers or importants are open, that line goes in the PR body (`gh pr edit`, or the author adds it when opening); the no-bot PR gate reviews only commits after it.

**After the report**, if the build session is still open, findings follow `/eng-build`'s inline-fix rule: fix now when single-file, no new test scaffold, no design decision pending; otherwise one line to the user and ask.

---

**Review instructions for the sub-agent:**

You are reviewing code with fresh eyes. You did not write it. The principles and the full diff are inline; use them as your source of truth.

**Read the diff deeply first.** Every changed function: what it does, how it handles errors, what it assumes. Most findings come from here.

**Explore with purpose.** Read a file outside the diff only for a named concern the diff can't resolve ("this route doesn't check auth, let me read one existing route for a wrapper"). To check a pattern, read one example. If you're reading without a concern, stop and write findings.

**Order:** zoom out first (spec or PR description: does the approach make sense? if not, stop and say so), then the main files, then the rest. With a slice map, review each slice in order (one capability end-to-end? builds alone? leaks into another slice?), then the whole diff once for cross-slice problems. Tag each finding with its slice.

**Principles.** Judge against the project's principles in CLAUDE.md / AGENTS.md, leading with:
- **Simplicity.** Could someone new read and change this without breaking anything? Cut concepts and dependencies, not just lines.
- **Quality.** Shortcuts documented with a plan to revisit? A TODO without a ticket is a wish: flag every unowned TODO.
- **Ownership.** Anything opaque, "works but I don't know why"?
- Then YAGNI, forced abstractions, irreversible decisions handled with care and reversible ones not over-planned, compounding, and the project shape rules from CLAUDE.md / AGENTS.md, leading with the most-violated.

**Root cause vs. symptom.** Read the callers, callees and types the change sits in before judging. Flag a guard hiding a broken invariant, a retry hiding a broken contract, a cast silencing a modeling error, a fix in module A that belongs in module B's contract, and a "don't do X" comment where a type, lint or runtime check would make X impossible. Ask of the whole change: if this requirement had been known from the start, would the code look like this?

**Legacy dual paths.** A new API added while the old one stays alive. With no external consumers, callers migrate and the old path goes in the same PR.

**Code quality.** Look for a code-judo move: a reframing that uses the existing architecture so branches, modes, helpers or layers disappear; name what disappears. Then the smells, each a presumptive **important** unless the diff justifies it: a file pushed past the project's size limit (else past ~1k lines); a special-case conditional, one-off boolean or nullable mode inserted into a flow it doesn't belong to; a bespoke helper where a canonical one exists (grep first); logic in a layer that doesn't own the concept; pass-through wrappers. Prefer a few high-conviction structural findings over cosmetic ones. Three duplicated lines beat a premature abstraction.

**Verification.** Does the code check the real thing, or a proxy (a file timestamp, cached state, a derived value, a delegate's self-report instead of its actual output)?

**Spec alignment** (skip on fix branches):
- Missed or changed acceptance criteria are justified only by a `### Deviations` entry with evidence. Could each named proof fail? A test that passes if the code under test did nothing is not proof. A tick backed by "verified" or "confirmed" instead of a checkable command, run or screenshot is an **important** finding.
- Out-of-scope items included? Spec drift from `### Performance architecture` (spec said parallel, code shipped serial)?
- **Docs left behind (every mode, fix branches too).** For each type, file, flag, command or contract the diff deletes, renames or changes the mechanism of, grep the standing docs (CLAUDE.md / AGENTS.md, decision records, `docs/solutions/`, READMEs). A hit the PR doesn't update is **important**, and so is a new hard-to-reverse contract no decision record names. A doc that newly copies a value the code owns is a **nit**.

**Correctness lens** (no bot, or range mode). In range mode, also state the one fact the slice is safe because of, and whether you read it, traced it, or ran it. Show the call chain for every finding.
- **Reruns and concurrency.** What if this runs twice, or a previous run crashed halfway? "Depends on what was left behind" means a reconciliation step is missing. Shared mutable state (files, rows, branches, caches) touched by several actors is serialized by structure (a lock, phases, one owner), not by convention.
- **Security.** Every new route or action checks authorization (ownership or tenant), not just login; untrusted data never reaches SQL, shell, HTML or a prompt uninterpolated; webhook signatures verified before the body is trusted; no secrets in code or logs.
- **Types.** External data (API responses, rows, LLM output) parsed through a schema before use; no casts or non-null assertions papering over a real type.
- **Performance.** N+1 queries, serial awaits that could run in parallel, unbounded work over user-controlled sizes, request-path work that belongs after the response, query shapes with no index.
- **AI input** (when the diff builds prompts, registers agent tools, or consumes LLM output): untrusted content interpolated into prompts unmarked; LLM output executed, rendered as HTML, used in queries or trusted for authorization; lower-privileged data planting instructions a higher-privileged AI session reads.

**Not findings:** a stylistic preference on code that clearly works; "I'd write it differently". An architecture finding names a real consequence (a future change breaks, a class of bugs is enabled). A hypothetical with no reachable path is dropped, unless data loss, security or money is at stake: then report it as unverified.

**PR shape.** A large PR is fine with a slice map and green per-slice commits. Flag any item bundled from `/eng-spec`'s forced-split list. **Calibration:** approve once the change improves overall code health, even if it isn't perfect.

**Output:** one-line verdict (**looks good** / **has concerns** / **needs rework**); each issue with the principle or pattern violated, labeled **blocker**, **important** or **nit**, plus a concrete fix in 1-2 lines; matched `docs/solutions/` entries inline; uncertainty said plainly with what to investigate; one specific line on what the code does well.

---

## PR-gate mode (`/eng-check <PR#>`)

The converging merge call. A review bot finds something on every commit forever; this gate decides when to merge. Bot flow if CLAUDE.md / AGENTS.md declares one, no-bot flow if not. Both return the same STATUS templates.

### With a review bot

Written for Codex (`chatgpt-codex-connector[bot]`); for another bot, swap in its login and signals.

1. Fetch: `gh pr view <n> --json number,title,state,isDraft,mergeable,headRefName,headRefOid,baseRefName,reviewDecision,statusCheckRollup,url,body,commits,reviews,comments` (`headRefOid` is the reviewed head the merge pins), the inline findings (`gh api repos/<owner>/<repo>/pulls/<n>/comments --paginate`), and the PR body's reactions (`gh api repos/<owner>/<repo>/issues/<n>/reactions`). Codex leaves a `+1` reaction instead of a review when it found nothing; without reading reactions the gate waits forever on clean reviews (2026).
2. Take AGENTS.md's severity rubric and convergence rules verbatim, else the P0/P1/P2 definitions below.
3. **Map fix commits to findings.** With a fix-commit convention, match commit subjects to findings. Without one, a finding is **likely addressed** when a later commit touches the same function or nearby lines; the sub-agent confirms in the code.
4. **Open findings:** each bot inline comment with its round, file, line, body and P-level, unless a later fix commit addresses it.
5. **Scope-outs:** items under `## Out of scope`, `## Deferred`, or `## Follow-up issues` in the PR body. Matching findings are suppressed.
6. **Waiting state.** A review signal on the latest commit is an inline comment, a formal review, or a `+1` reaction, each newer than the commit. No signal and the commit is under 30 minutes old: `waiting`. Past 30 minutes: flag a possibly stalled bot and classify anyway.
7. Spawn one merge-gate sub-agent with all of the above inline plus the merge-gate instructions below, and use its verdict as the report.

### Without a review bot

1. Fetch the PR state as above, plus `gh pr diff <n>`, and CLAUDE.md / AGENTS.md.
2. Map the slice map to commit ranges and parse scope-outs as above.
3. **Find the recorded local verdict.** If the PR body has `eng-check: <verdict> @ <sha>` and that SHA is in the PR's history, review only `git diff <sha>..<head>`. No commits after it: return `ship` with gist "clean, local review @ <sha> covers head". No line, or the SHA is gone (a force-pushed rebase): full review.
4. Spawn one fresh reviewer that hasn't seen the build or any earlier review, with the local-mode package and instructions (architecture plus the correctness lens) and the merge-gate instructions. Map blocker → P0, important → P1, nit → P2, re-check each against the definitions below, and return `ship` or `fix-then-ship`.

---

**Merge-gate instructions for the sub-agent:**

You are the deciding merge gate. Return `ship`, `fix-then-ship`, or `waiting`. Addressed findings are informational. Confirm **likely addressed** ones in the code and treat them as open if the problem is still there. Scope-outs are out of this verdict. A `+1` reaction with no inline comments means zero findings: `ship`.

1. **`waiting`** returns immediately with the gap (latest SHA and minutes since push, last reviewed SHA).
2. **Re-classify each open finding by its blast radius on this diff.** The bot's label is a hint.
   - **Real P0:** merging now causes a concrete bad outcome: data corruption, a security exploit (auth bypass, unsigned webhook on a production path, exposed secret), a realistic money-loss path, missing tenant isolation. Ship-blocker.
   - **Real P1:** a real bug with narrow blast radius: an edge case, an observability gap, partial state on a recoverable path.
   - **P2:** taste, a sibling of an addressed pattern, future cleanup. Suppressed unless it has a concrete blast radius the rubric misses.
3. **Pattern-dedup:** the same pattern across files counts once.
4. **Verdict:** no real P0 or P1 open → `ship`. Real P0 open → `fix-then-ship`. Real P1 with a small fix (single file, no design decision, no new test scaffold) → `fix-then-ship`, fixed inline. Real P1 that needs its own scope (cross-file refactor, new scaffold, pending decision) → `ship`, recommending follow-up issues be filed before merging. The bar for deferral is "needs its own scope", not "is a P1".
5. **Judge per finding, not by round.** Late rounds are usually taste and sibling noise, and this gate is the layer that says "good enough". A real security hole found at round 8 is still real.

**Output: exactly one template.** No extra sections, no recap. "Codex" stands for the project's bot; in the no-bot flow the `ship` gist names the fresh review ("clean", "fresh review, 3 nits").

```
STATUS: fix-then-ship · <count> P<sev>s, <one-line gist>

**P<sev>** `<file:line>` · <one-line concern>
   Fix: <concrete one-line action>

Apply <all|both|the fix> inline?
```

```
STATUS: ship · <gist, e.g. "clean", "2 P1s deferred to #94, #95">

Pre-merge: /deslop
Merge: <merge command>
```

```
STATUS: waiting · Codex hasn't reviewed <sha-short> yet (<minutes since push>)

Re-run in ~5 min or use `/loop /eng-check <n>`.
```

`<merge command>` is the project's merge convention from CLAUDE.md / AGENTS.md (this is the one home of the default): `gh pr merge <n> --rebase`, so per-slice commits survive on main. **Pin the reviewed head:** the command always carries `--match-head-commit <headRefOid>`, so a push after the verdict makes the merge fail instead of shipping unreviewed code. If it fails on that guard, re-run `/eng-check <n>`; never drop the flag.

**`/loop` parses this:** `STATUS:` is the first thing on the first line, then a space and the token; the gist after ` · ` is never empty; in `fix-then-ship` every finding is a bold P-level + `file:line` + one-line concern with an indented Fix line, no headings between, and the apply prompt is the last line.

With a bot, the gate judges existing findings and doesn't generate new ones. Without a bot, the fresh review is the only reviewer and covers both lenses.

---

## Compound draft (automatic)

After the review, ask: did this change involve something non-obvious a teammate would hit again, that the code, docs and error messages don't reveal? Usually not; then do nothing. If so, write a 10-20 line seed to `docs/solutions/.drafts/<descriptive-name>.md` with frontmatter `title`, `date`, `tags`, `pr:` (the PR number, or the branch name when no PR exists yet; never empty or `none`, the session-start hook looks it up), `status: draft`, then `## What was non-obvious` and `## Signal` (the findings that flagged it). After the PR merges, `/eng-build`'s Capture step promotes it.
