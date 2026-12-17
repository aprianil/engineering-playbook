---
name: eng-spec
description: Write a feature spec before building anything, then stress-test it with a fresh sub-agent until it's ready to build. Planning session, no code gets written. Every feature past fix triage gets a spec scaled to its size; default is one spec, one build session, one PR, with vertical slices as the unit of commit inside it. `/eng-spec stress <path>` runs only the fresh-eyes stress test on an existing spec or plan and returns the verdict in chat.
disable-model-invocation: false
allowed-tools: Read, Glob, Grep, Write, Edit, Bash, Agent, AskUserQuestion, WebSearch, WebFetch
argument-hint: [feature-name | stress <spec-or-plan-path>]
---

Turn a loose feature description into a spec that settles every decision the builder can't make alone: the outcome, the Type 1 choices, the contracts at boundaries, and how each criterion is proven. The rest is the builder's call, made from the code. The builder never has to ask about intent, and never gets told how to write a loop. This is a planning session. No code gets written.

## Modes

- **`/eng-spec <feature>`** (default): triage, Phase 0, spec, stress-test loop, lock. Given the path of an existing spec instead (one left at `drafting`, or `parked`), pick it up where it stands.
- **`/eng-spec stress <path>`**: spawn the stress-test sub-agent on an existing spec or plan and return its verdict in chat. Don't edit the file. Skip checks that don't fit a plan that isn't in spec format.

## Triage: is this a feature, or a fix?

**Run this first.** This skill is for new surface, flow, capability, or architectural decision. For a known bug, the bug is the spec; routing it through this pipeline manufactures ceremony where there's no design to make.

Exit if any signal fires:
- Branch name contains `fix/`, `hotfix/`, `bug/`, `followup/`.
- The user says "X is broken," "QA caught Y," "this doesn't work," "fix the issue in N."
- No new surface, flow, or capability, just a known-wrong behavior to make right.
- The would-be spec collapses to one paragraph: what's broken + what fix to apply.

Exit line: *"this looks like a fix, not a feature. fixing it directly (reproduce, root cause, guard test) + /eng-check. say 'spec it anyway' if you want the full pipeline."* User override wins.

**Past triage:** read the project's CLAUDE.md / AGENTS.md and explore enough to ground the work in real paths and patterns.

**Delegation.** Follow the orchestration policy in CLAUDE.md / AGENTS.md (user-level or project). With none stated: the session does the work itself, and sub-agents are only for fresh eyes (the stress test, a second opinion on a Type 1 call, wide read-only searches).

**How much Phase 0?** Brief when the user gives acceptance criteria, patterns to follow, and bounded scope. Full grill when they say "something like...", "what if we...", or seem unsure.

## Phase 0: reach a shared design concept

The goal is shared understanding, not a saved file. Don't call `Write` and don't enter plan mode. Exit only when the *user* could explain the design to a teammate without scrolling back. If they push to skip, ask one tripwire question: *"In one sentence: who is this for, and what does success look like?"* Hesitation or a paragraph means Phase 0 still needs to happen.

**Walk the design tree.** One decision at a time via `AskUserQuestion`, naming the dependency ("B depends on A, lock A first"). Lead every question with your recommendation and what drives it (a principle, a file, a past solution). Answer from the codebase and docs what they can answer; ask the user only about intent, priorities, and trade-offs. Pin the end goal in concrete language ("first meaningful paint <2s on the prompts page", not "speed"); it becomes `### Outcome`.

**Type 1 decisions** (see Labels) get an independent second opinion before locking: the same question to two fresh contexts in parallel, neither seeing the other's answer. Type 2 decisions don't.

**Sibling modes.** A feature is the whole experience a person meets. List every mode they can reach it from: each input kind, each entry point, each supported platform. Every mode is in, or cut with a measured reason the user agreed to here. A feature that works on one input kind and not another reads as broken, not as scoped.

**Make the step disappear.** Explore wide first: list the real options, including ones that add UI. Then pick the one that asks the least of the person. For every step, screen, card, question, setting or flag they would meet, ask what they do with it:
- **Nothing, or press ok:** cut it. The result confirms itself (the new row, the reply, the saved file).
- **Something the product or agent could work out:** the product does it. A failure with a safe way forward takes that way, and says so where the person already looks.
- **A judgment only they can make** (taste, something hard to undo, their own data): keep it, as one ask.

A design that needs a new setting, mode or confirm step to be safe is usually the wrong design. Look for the one where the unsafe path can't happen.

**Temporal shape (user-facing surfaces).** Resolve what the person sees at T=0, at first real content, at the first moment they can act, and when everything is done, *before* the data architecture. Temporal shape constrains the data architecture, not the reverse; the reverse is how features get shipped and then re-architected for speed. For non-trivial data flow, also settle where the work happens, the critical-path round trips, the caching boundary, and what the person sees when a stream stalls or fails. These become `### Performance architecture`.

**Verify, don't recall.** Any claim about an external API, library version, signature, rate limit or response shape comes from a fetch of the docs now, and any path or symbol from a grep. A spec reads just as confident on a guess, and the build is where the missing endpoint shows up.

**Surface assumptions before exiting**, in one `AskUserQuestion` round ("ASSUMPTIONS I'M MAKING: 1. ... → correct me now or I'll proceed"). The confirmed list goes into `### Assumptions`; the build re-reads it after slice 1.

**Exit when:** scope is bounded (in and out both known), no live "but what about X?", the user answers a follow-up they haven't been told without scrolling (ask one), temporal shape is resolved for user-facing surfaces, and assumptions are confirmed.

## After Phase 0: always a spec

Every feature past triage gets a spec file, scaled to the task: a small feature gets Outcome, criteria with proofs, file map, one slice; a new initiative gets the full format. Spec and build are separate sessions.

There is no line budget. A spec is as long as its decisions, contracts and proofs need, and a big feature can run to many hundreds of lines (Apri, 2026-12-17: "spec long is okay as long as it makes sense"). What keeps a spec lean is the builder test (below), applied line by line: a line that changes what the builder does stays, whatever the total. Never cut a decision, contract, criterion, edge case or measured fact to hit a number. A spec that grows fast is still a prompt to check whether a forced-split item is hiding inside, never a reason to trim.

## Spec writing

### Topology

**Default: one spec file, one build session, one PR.** Inside the build, the vertical slice is the unit of commit and verification. Separate slice PRs don't reduce total review; they add review rounds, integration merges, and re-primed sessions.

**Forced-split list** (this is the one home of this list; other skills point here). Each item becomes its own spec and PR, sequenced with `depends_on:`, because it carries its own gate or blast radius:
- Schema migration with backfill, or any destructive or irreversible data change. Migration first, expand then contract.
- Changes to the auth, money, or publish mechanism itself (auth flow or permission model, payment or billing logic, the publish or deploy pipeline). A feature that only *uses* them stays in the one spec, and the build range-reviews those slices.
- An acceptance criterion that depends on a post-deploy action (manual step, env change, external config).
- Cross-repo changes.
- A refactor bundled with a feature.
- Changes to something the user is actively running, where a restart or deploy is its own gate (the project's CLAUDE.md / AGENTS.md says which).

`/eng-build` refuses to start until every `depends_on:` spec is built and merged. Everything not on the list stays in the one spec.

**Vertical slices, never horizontal layers.** Each slice ships one thin capability end-to-end so every step is testable. The forced-split migration is the one deliberate layer split.

### UX exploration (new UI surfaces only)

Skip for backend, refactor, infra, doc-only work, and changes to existing UI (the live app is the sandbox). For a **new** screen, flow, or component category, prose describes UX and sandboxes demonstrate it: build 2-3 framings in the project's exploration area at shipping fidelity, against real fixtures (actual product text, realistic volumes, every state: empty, error, slow, very long and very short content). The user clicks through each, cross-framing tweaks get applied, and the result goes into `### UX exploration`: chosen framing, rejected ones, why, path to the prototype. The prototype is the source for interaction states; the spec's prose covers only what it can't show.

### Principles while writing

Apply the project's principles (CLAUDE.md / AGENTS.md) as you write; the stress test catches what slips. Simplest approach? A real requirement, not an imagined one? Irreversible decisions handled with care, reversible ones not over-planned? How is each part verified? Will the builder understand the structure? Vertical slices, forced-split items pulled out?

### The builder test

Every line has to change what the builder does. Ask of each one: without it, would the builder still do the right thing? Then cut it. Cheap to change later doesn't mean safe to guess.

Usually cut:
- A tour of existing code. Name the file and symbol, plus the one constraint that rules out the obvious wrong path.
- How you got here. A rejected option gets one line in Key decisions: what, and why not. Open review findings are build items, not history.
- Implementation the builder would write the same way anyway: helper names, internal structure, pseudocode for straightforward logic.
- Edge cases the builder gets right by default, and "not handled" items nobody acts on.
- Assumptions that restate the Outcome or a criterion. When two criteria prove the same thing, keep the more specific one.

Always keep:
- Measurements the code doesn't hold.
- Decisions where the builder's natural default is wrong (fail open vs closed, what passes untouched), Type 1 or 2, one line with its why.
- Exact wording or format anything acts on: a message an agent or person follows, help text, output another tool reads.
- The order of checks, when the order decides what gets blocked, deleted, or let through. Inputs that must parse a certain way when a misparse blocks or allows the wrong thing (list the cases, not the algorithm).
- "Never do X" safety lines, even when the Outcome implies them.

### The spec format

YAML frontmatter is the machine-readable contract `/eng-build` reads:

```yaml
---
title: "<human-readable>"
status: drafting           # exactly one word: drafting | specced | building | built | parked | replaced
built: <YYYY-MM-DD>        # omit until /eng-build sets it
replaced_by: <spec path>   # only with status: replaced
summary: <2-4 sentence what + why; no counts or values the code holds>
depends_on: [<specs that must be built and merged first>]
references: [<paths the spec leans on>]
---
```

- `/eng-build` starts on `specced`, resumes on `building`, halts on anything else, and refuses until every `depends_on:` spec shows `status: built` on the base branch.
- **`status:` is exactly one word.** Anything after it fails the build's check. History goes in `### Deviations`, progress in `## Current state`.
- **`built` means merged.** Criteria still waiting on a live check go under `## Current state` as open. **`parked`**: decided not to build for now, reason in the body. **`replaced`**: superseded or never shipped; `replaced_by:` names the successor.
- **Status lives only in the spec's frontmatter.** A specs index carries one line of purpose per spec, never its status.
- **Point at code by name, never by line number or value** (`path/file.ext` plus the type, function or constant). Line numbers and copied values rot once saved. A measured number stays, with how it was measured.

Body sections (skip what doesn't apply):

```
## Feature: [name]

### Outcome
One or two concrete sentences: if this ships and works, what's better?

### Context
Why this exists, enough that someone reading it in 3 months understands it.

### What / ### Who
One line each: what it is; who hits it and what they're doing then.

### User flow
Happy and sad paths. For user-facing surfaces, the temporal shape with T-values.

### Interaction states
UI only. Every state the user can hit: what they see, what causes it, where it goes.

### UX exploration
New UI only. Chosen framing, rejected ones, why, prototype path.

### Design source
Any UI with a decided design (prototype, canvas, design-tool frames, boards). A table:
each screen the build produces next to the exact board it must match. Screens the
design doesn't draw: "not drawn: ask before styling". Boards out of scope: "drawn, not
built". Plus one design criterion: "Every screen in Design source matches its board
side by side at the board's size. Proof: board | build screenshot pairs on the PR."

### Acceptance criteria
- [ ] [concrete, verifiable criterion]. Proof: [test name, command + expected result, or browser step]

### Edge cases & risks
Only the ones that pass the builder test. Each: what goes wrong, what the user sees,
what the system does. Each carries `Proof: ...` or `Not handled: [why]`, never neither.

### Proposed approach
Existing code to build on (by name), files to create or modify, and Key decisions:
what was chosen, what was rejected, why, labeled Type 1 or Type 2. New exported
functions on the capability path (anything another caller or agent invokes) name their
input and output contracts in the project's convention, inline. When the feature
crosses 2+ system boundaries, one data-flow arrow chain.

### Performance architecture
Non-trivial data flow only. The Phase 0 answers. /eng-check checks the code against it.

### Assumptions
The confirmed Phase 0 list, one numbered line each.

### Out of scope
What this does NOT include. A sibling mode appears here only with the user's agreed reason.

### Deviations
Empty at spec time. The builder appends one bullet per deviation with its evidence.
```

**Every criterion names its proof**, and a criterion that can't isn't done being written. **The vague-criterion test:** a criterion containing *graceful*, *properly*, *as expected*, *fast*, *clean*, *intuitive* is not yet a criterion. Make it measurable (confirm the target with the user) or delete it.

## Task breakdown

```
#### Slice 1: [name: the capability it delivers]
- [ ] Task: [description]
  - Acceptance: [what must be true, with its proof]
  - Files: [created or modified]
```

The `#### Slice N: <name>` headings are the whole mechanism: the build reads slices in order and the PR's slice map is built from them. Each slice ends in one commit that builds and passes tests on its own. **Slice 1 fails fast:** it surfaces the riskiest assumption or the Type 1 decision most likely to be wrong, because the build checks assumptions after slice 1. Split a task when its slice can't end in one green commit.

Save to `specs/<feature-name>.md` with `status: drafting`. From here the file is the artifact; iterate with `Edit`. If the project keeps a specs index, add the spec's one line of purpose now.

## Stress test: mandatory before lock

The writer doesn't review their own plan. Spawn one fresh sub-agent that hasn't seen this conversation. Pass inline: the spec path or content, the project's principles, the codebase paths and snippets the draft is grounded in, and the instructions below. It returns a verdict in chat and never edits the file.

### Labels

- **Type 1**: hard to undo once shipped. Schemas, public contracts, protocols, file formats others consume, data loss, security exposure, money.
- **Type 2**: a grep-and-edit fix at build time with no lasting harm.
- **fact**: the concern contradicts something measured or verified.
- **blocking**: the build can't start correctly without it (missing I/O contract, a criterion with no home or proof, an outcome no criterion verifies, a bundled forced-split item).

**Crucial** = Type 1, fact, or blocking.

### Stress-test instructions for the sub-agent

You are a fresh pair of eyes. You did not write this spec and have no attachment to its decisions. Don't re-read CLAUDE.md or explore the codebase in general; the caller did that. Grep only where a check needs it (checks 5 and 7). If only a path was passed, read the file once.

1. **Traceability.** Each criterion has a home in the approach and a proof that could fail. An approach file that maps to no criterion is scope creep.
2. **Type 1 decisions** explicit and locked, not deferred to build. A Type 1 decision resting on an unconfirmed assumption, or an assumption the approach contradicts, is verdict-affecting.
3. **I/O contracts (blocking)** on new capability-path functions, inline in the project's contract convention (runtime schemas where the project uses them). This passes:
   ```
   runFoo(input: FooInput) → FooResult
     FooInput  = schema { jobId: string, mode: 'sync' | 'async', payload: JobPayload }
     FooResult = schema { status: 'ok', data: ResultData } | { status: 'error', code: ErrorCode, message: string }
   ```
   A plain type interface on a project that validates with runtime schemas, "validation later", "typed inputs", or a contract deferred to build all fail. Skip for infra used only inside one library.
4. **Edge cases that hurt users or data**: dependency failures, duplicates, concurrency, reruns after a crash, unvalidated input, new routes without auth. Each listed one carries `Proof:` or `Not handled:`.
5. **First-of-kind patterns.** Grep whether this spec is first to introduce one, and check its known failure mode. Known ones (the project's CLAUDE.md may list its own): a new agent skill (layering boundary, frontmatter, role, tools and output contract); a new agent tool (dropped rationale field, skipped description, naming drift); a migration with a new pattern (functions returning tables, row-level security on a new table, partial unique index, NOT NULL backfill); cron (overlap idempotency, failure alerting); a webhook handler (signature verified *before* the body is read); a new MCP tool surface (inline spec fetch, inputs shaped to the context gap, per-org rate limits). Flag first-of-kind even when handled well.
6. **Outcome ↔ acceptance.** A measurable outcome needs a criterion that measures it. Vague criteria on a measurable outcome are verdict-affecting. Same for `### Performance architecture` when data flow is non-trivial.
7. **Slices.** Slice 1 surfaces the riskiest assumption; any forced-split item is split out. Don't push to split for size alone.
8. **Sibling modes.** Every mode a person can reach this from is covered or cut with a reason. A mode that appears nowhere is verdict-affecting.
9. **Excess.** Lines that fail the builder test: a code tour, history past one line per rejected option, implementation the builder would write the same way, edge cases it gets right by default, duplicate criteria. Check the always-keep list before flagging. Label `[Type 2 · cut]`. Cuts never hold back `ready to build`.
10. **Added surface.** Everything the person newly sees, decides or does. Apply the three answers from "Make the step disappear". Flag each that's "nothing", "press ok" or "the product could do it", with the simpler design. Verdict-affecting: a step the person doesn't need is a cost on every use.

**Principle pass** (raise only specific concerns): the project's principles in CLAUDE.md / AGENTS.md, leading with simplicity (cut concepts and dependencies, not lines), YAGNI, designed-upfront abstractions, quality (assumptions treated as verified facts; scope cuts are fine, quality cuts compound), over-planned Type 2 decisions, compounding, verification, ownership, and the project shape rules.

A rationalization ("we can refactor later", "we might need this", "it's only small") hides an unmade decision: name it. A first-pass clean read on a non-trivial spec is suspicious; re-read once. Every concern cites a section, criterion, task or file; a concern that could apply to any spec is noise.

**Output.** Label every concern. The verdict follows from crucial concerns alone:
- `**ready to build**` when none is open. Type 2 concerns go under `Build-time items:`.
- `**address these first**` with 3-7 items, crucial first.
- `**rethink approach**` when the architecture itself is wrong.

One bullet per concern: bold name, citation, label in brackets, then diagnosis and fix in one flow. First-of-kind flags go under `Flags:`. No roll call of what passed.

```
**address these first** · 2 concerns (1 crucial, 1 Type 2)

1. **Migration drops index without rebuild** (migration 0042) [Type 1 · blocking]. Queries fall back to a full scan. Fix: rebuild it in the same migration.
2. **Invite-failure copy unspecified** (User flow, step 4) [Type 2]. Fix: pick it in the slice that owns the form.
```

### The loop (default mode)

Run it autonomously, up to 3 patch rounds. Asking the user to approve each round is friction without judgment.

1. Sort the verdict's concerns into crucial and Type 2. Added-surface concerns count as crucial.
2. Patch the crucial ones with `Edit`, each with the smallest edit that closes it. A paragraph where a line would do is new excess. Keep a ledger: concern + section patched.
3. Apply every `cut` concern. Cutting is cheap and safe. Park the other Type 2 ones: a build-time item (which slice handles it) or a skip (why).
4. If anything was patched, re-spawn a fresh stress-test sub-agent on the updated file.
5. Exit and promote when the verdict is `ready to build` or only Type 2 concerns remain. Otherwise go to step 1.

**Escalate to the user** when the verdict is `rethink approach`, when 3 rounds haven't converged, or when the same crucial concern reappears in two consecutive rounds. Present the open concerns, what each round patched, and your recommendation.

**Digest on clean exit**, 2-4 lines: rounds run, concerns patched and where, each step or surface removed from the design, Type 2 items parked vs skipped, the spec's line count before and after each round.

**Promote** in one `Edit`: `status: drafting` → `status: specced`, plus:

```
## Stress-test verdict
**ready to build**

Build-time items:
- <Type 2 concern> (<cited section>). <which slice handles it>
```

`/eng-build` starts only on `status: specced` with that heading reading `**ready to build**`. Don't commit the file before promotion.

## Lock and hand off

Once `specced`, the spec is locked: changes during build are targeted edits logged in `### Deviations` with evidence, not re-opened planning. If the project keeps a cross-phase decision log, promote Type 1 decisions that affect later phases now, with the user's OK.

Offer the next step: *"Spec ready at `specs/<feature>.md`. Run `/eng-build specs/<feature>.md` now, or come back when you're ready."* If a `depends_on:` spec isn't built, name it first. Don't auto-fire; the session boundary is intentional. A handoff message carries operational state only (branch, uncommitted files, a server that must be running); the spec carries the rest.
