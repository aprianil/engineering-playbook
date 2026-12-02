---
name: eng-build
description: Build a feature from an approved spec file. Execution session, the planning is already done. Ships the whole spec in one session and one PR, slice by slice (one green commit per slice, an assumptions check-in after slice 1, range reviews on risk slices).
disable-model-invocation: false
allowed-tools: Read, Write, Edit, Glob, Grep, Bash, Agent
argument-hint: [spec-file]
---

Build a feature from an approved spec file. The planning is done; acceptance criteria are the definition of done, and the project's CLAUDE.md / AGENTS.md are the constraints. Figure out the best way to get there.

**Before starting:** read the project's CLAUDE.md / AGENTS.md (they declare the orchestration policy, any PR review bot, the commit and merge conventions, and what's safety-critical), then the spec file completely. No spec path given: ask, or list `specs/`.

**No spec?** Stop and route: features go to `/eng-spec` first (a small feature gets a short spec), fixes skip the spec (reproduce, root cause, guard test, then `/eng-check`). A build from conversation memory has nothing for the review to check against and nowhere to log deviations.

## Preconditions

Pass silently. Speak only to halt or ask.

1. **Status decides the entry:**
   - `status: specced`: start a new build.
   - `status: building`: resume. Read `## Current state` and `### Deviations`, then continue at the slice `## Current state` names.
   - `status: built`: halt: "spec is already built (built: <date>); start a new spec for new work."
   - `status: replaced`: halt: "spec was replaced by `<replaced_by>`; build from that one."
   - `status: parked`: halt: "spec is parked; its body says why. Unpark it with `/eng-spec <spec-path>` first."
   - Anything else, or anything after the status word: halt: "spec is `<status>`, not ready to build. Run `/eng-spec <spec-path>` to finish it." (For trailing text: "status must be one word; move the rest to `## Current state` or `### Deviations`.")
2. **Verdict:** a spec with frontmatter must have `## Stress-test verdict` followed by `**ready to build**`. Otherwise halt: "spec has no clean verdict. Re-run `/eng-spec <spec-path>`." Pre-rule specs with no frontmatter skip this silently.
3. **Dependencies:** every `depends_on:` spec shows `status: built` on the fetched base branch (`git show <base>:<path>`). Otherwise halt and name them.

Trust the spec. If something looks outdated or unclear, flag it before writing code; if it's clean, start without reading it back. The `Build-time items:` list under `## Stress-test verdict` gets handled item by item in the slice each touches, or skipped with one line in `### Deviations`.

**Keep the spec true.** A Type 2 change (internal structure, naming, ordering) gets a spec update, a `### Deviations` bullet with the evidence, and the build continues. A Type 1 change (data model, API shape, public contract) stops the build and goes back to the spec. **Re-spec tripwire:** updating 3+ criteria, several key decisions, or the approach itself in one session means you're re-specifying; stop and ask "the spec has a gap in [area], update it or re-spec?" **Forced-split tripwire:** hitting an item on `/eng-spec`'s forced-split list that the spec didn't split out: stop and ask. Link the spec from the PR body.

**Decided design is the UI's source code.** If the spec has a `### Design source` or links a design, pull the design's source files before the first UI slice and lift its markup, styles, components and assets into the project's real modules. When the design has no code, take its exact measurements, colours, type and assets. Never redraw a screen from the spec's words. Capture each board as an image at its own size for the side-by-side check. Any visible difference from a board is never a Type 2 deviation: stop and ask the designer. A screen the design doesn't draw gets styled from the same pieces and shown before it ships.

## Delegation

Follow the orchestration policy in CLAUDE.md / AGENTS.md. With none stated: the session implements every slice itself (a coder round trip re-reads the repo and is slower than working in the context that already holds it), and sub-agents are only for fresh eyes: range and final `/eng-check` reviews, the QA pass, a second diagnosis when debugging stalls, and wide read-only searches. Pin sub-agent models deliberately; unpinned ones inherit the main model.

## The slice loop

Build the spec's `#### Slice N:` sections in order, all in this session, all into one PR. Specs without slice headings: treat each task, or each run of dependent tasks, as a slice. On a new build, set `status: building` before slice 1.

For each slice:

1. **Build and verify.** Tests pass, the app builds, and the slice's flow works end-to-end *in the real surface*: a browser for web, the simulator or device for mobile, the app window for desktop, the terminal for a CLI. Types and tests prove the code; driving the real surface proves the feature, and catches what the compiler can't (runtime console errors, failed requests, broken navigation, stale caches). After server-side changes, reload fresh before re-verifying; a stale response makes a correct change look broken. **UI slices with a design source:** a board | build screenshot pair per screen at the board's size, same data where possible, every visible gap fixed before the commit.
2. **Commit.** One commit per slice (or a short run ending green) naming the slice, in the project's commit convention. The slice's last commit builds and passes on its own, so the PR can be bisected and reverted slice by slice.
3. **Read the slice's whole diff** before the next slice. Catch breakage while the cause is obvious.
4. **After slice 1 only: assumptions check-in.** Re-read `### Assumptions` and the Type 1 key decisions against what slice 1 revealed. A changed Type 1 decision stops the build; a Type 2 change gets a `### Deviations` bullet.
5. **Risk slices get a range review.** A slice that uses auth, money, or publish paths, adds a migration, or touches anything the project marks safety-critical gets `/eng-check <first-sha>^..<last-sha>` before the next slice. Skip it when the risk slice is the last one; the end review covers it. Ordinary slices are reviewed once, at the end.

State progress briefly after each slice: name, commit, verify result.

**Current state checkpoint.** Before compaction, or when the session nears it, rewrite `## Current state` at the end of the spec: what's built, which slice is next, any open thread (failing test, blocked decision, half-done file). A fresh session resumes from it.

**When something breaks** and one attempt doesn't fix it: preserve the evidence, reproduce, write 3-5 hypotheses before testing any, find the root cause (one that doesn't explain why this never broke before isn't it yet), fix it, and add a guard test that fails before and passes after. Show both runs. Revert speculative guards from rejected hypotheses. If the loop stalls, put the evidence to two fresh contexts in parallel, neither seeing the other's answer; a second independent diagnosis beats a third lap in a biased one.

**While building, hold these in mind** (judgment, not steps; if something feels off, pause and flag it):
- **Abstraction tripwire:** extracting an abstraction with one current use? Inline it. Wait for the third instance. Discover, don't design.
- Am I building for a real requirement or an imaginary one?
- Can someone understand this behavior without opening multiple files?
- **Input tripwire:** a function written without thinking about empty, null or unexpected input isn't finished.
- What else does this change touch? What breaks if it fails?
- The project's principles in CLAUDE.md / AGENTS.md.

**Scope.** Touch only what the slice needs. Something unrelated that needs fixing gets flagged, not silently fixed.

**Findings on this build get fixed now** (this is the one home of the inline-fix rule; `/eng-check` points here). When a range review, QA, or your own verify finds a problem in work this session did, fix it in the session if it's a single-file change, needs no new test scaffold, and has no design decision pending. Otherwise surface it to the user in one line and ask. Never auto-spec the fix and never quietly file a follow-up: the next session would re-load the code, re-read the finding and re-learn the deferral, which costs more than the fix.

## Done

Present the result as the spec's acceptance checklist, led by `Acceptance: <pass>/<total>`. Tick `[x]` only with proof the reader can check without trusting you: the command and its real output, the test name and its run, a screenshot of the real surface. "Verified" or "confirmed working" is a claim, and a claim is `[ ]`. Unmet criteria are `[ ]` with `file:line` and the gap.

```
Acceptance: 4/5
- [x] AC1 invite link expires after 7 days. Proof: `npx vitest run invite-expiry`, 3 passed
- [x] AC2 sender sees confirmation. Proof: Settings > Team > Invite shows "Invite sent" (qa-ac2.png)
- [ ] AC5 resend is idempotent. Gap: src/lib/invites/send.ts:42 retries create a second token
```

**QA with fresh eyes.** For anything with a UI or user-facing behavior, spawn a fresh agent (not this session) in the background to try to break it, on a deliberately pinned model (QA rigor lives in the prompt, not the tier). Make sure the app is running first. Pass inline: the acceptance criteria, the edge cases with their proofs, where the app runs, a short summary of what changed, and board images when there's a design source. The prompt says:

> You are a QA tester. You did not build this. Drive the running app with the project's browser or app-driving tools the way a real user would: through the UI, no direct API calls, no internal URLs, no reading the source. Don't write test files. Stay within the surfaces the change touches. Run the happy path, then every listed edge case's proof, then your own probes: empty and unexpected input, rapid repeats, back and refresh mid-flow. Watch the console and network for errors a working-looking screen hides. Flag anything that feels unfinished to a user (no feedback after an action, unclear state, dead air, confusing copy) and roughly time the critical path. Every screen must match its board; any visible difference is a break, not taste.
>
> Report `STATUS: pass` and nothing else, or `STATUS: breaks` / `STATUS: feels-off` followed by one bullet per finding: **break** or **feels-off** · <page or component> · <one-line concern> · <what surfaced it>. No traversal log.

Fix what it finds, then re-check only what failed. Skip QA for backend-only changes or when there's nothing running to test.

**Final screenshots, after `STATUS: pass` only.** Walk the spec's User flow once and capture the happy path (usually three to five frames) plus each user-facing sad state the spec names. Save under `docs/qa/<feature-name>/`, named by moment (`01-empty.png`), in one `qa: screenshots` commit. A fix after this point means retaking the walk, so the PR never carries a stale image. Proof is the after state: never rebuild a pre-fix copy to stage a before shot. The before is already on record (the bug report, the failing criterion, the spec's sad path), and staging it doubles the work and gives anything that drives a live app a second place to land. Pair a before only when the change is visual and a before image already exists.

**Mark the spec built.** `status: built` plus `built: <YYYY-MM-DD>`. Criteria still waiting on a live check go under `## Current state` as open; the status still says `built`. A spec this build retired gets `status: replaced` with `replaced_by:`.

**Docs move with the code, in this PR.** List what the diff removed, renamed or changed the mechanism of (types, files, flags, commands, wire or file contracts), grep the project's standing docs for each (CLAUDE.md / AGENTS.md, decision records, `docs/solutions/`, READMEs), and fix every hit. A new Type 1 contract gets named in its decision record. Where a doc copies a value the code owns, replace the copy with a pointer to the code.

## Ship

**PR body:** a slice map (one line per slice: name, commit range, where the risk sits), a link to the spec, `## Acceptance` (the same checklist as Done, one line per criterion and handled edge case, each with its proof; UI lines embed their frame by raw branch URL, since relative paths don't render), and `## Out of scope`. A UI PR without `## Acceptance` is not done.

```
## Slices
1. invite schema + send API · a1b2c3d..e4f5a6b · risk: token generation (range-reviewed)
2. accept flow · f7a8b9c..0d1e2f3 · risk: none beyond UI states

## Acceptance
- [x] AC2 sender sees confirmation. Proof: browser
  ![AC2](https://github.com/<owner>/<repo>/blob/<branch>/docs/qa/invites/02-invite-sent.png?raw=true)
```

**Before pushing, run `/eng-check`** (local mode). A fresh reviewer reads the slice map and reviews slice by slice. Once no blockers or importants are open, put its line (`eng-check: <verdict> @ <sha>`) in the PR body; the PR gate reviews only commits after it.

**After pushing:** with a declared PR review bot, `/loop /eng-check <PR#>` until the gate is decisive. Without one, one `/eng-check <PR#>` pass covers the commits after the recorded line. Safety-critical code gets a second fresh review that hasn't seen the first verdict. When the coder and the review bot are the same vendor, the local `/eng-check` is the independent gate.

**Before merging, run `/deslop`**, so noise from review-fix iterations doesn't land on main. If it touches logic, re-run `/eng-check <PR#>`. **Merge** with the command `/eng-check`'s `ship` verdict gives.

## Capture (after merge, only if something surprised you)

Most builds teach nothing new; skip this then. Capture only what isn't findable from the code, docs, history, or error messages, and only if you can say in 2-3 sentences why it was hard to find. First ask whether the mistake can be made impossible or loud instead (a structure change, then a type, then a lint that names the fix, then a test), because nothing fails when a session skips a doc. What can't be enforced goes to:
- **CLAUDE.md / AGENTS.md**: a convention for all code in this project.
- **The engineering playbook** (via `/sync-playbook`): a timeless insight about building.
- **`docs/solutions/<kebab-name>.md`**: a non-obvious solution, one problem per doc, frontmatter `title`, `date`, `tags`, `pr`, then Problem, Why it's hard to find, Solution, Context. Promote this PR's drafts from `docs/solutions/.drafts/` too (combine the draft with `gh pr view`), then delete the draft.

Update an existing entry rather than adding a duplicate. Confirm each entry with the user before saving.
