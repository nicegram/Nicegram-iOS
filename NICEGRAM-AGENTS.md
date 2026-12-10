# nicegram-ios

A fork of **Telegram-iOS**, shipped as **Nicegram**. We periodically merge the
latest upstream Telegram into this repo, so **every change here must be written
to survive that merge with as few conflicts as possible.**

Most standalone feature work does **not** belong here — it lives in the sibling
Swift package **`nicegram-assistant-ios`**. This repo is for code that must
physically live inside the Telegram app.

## Relationship with nicegram-assistant-ios

The assistant is **vendored as a git submodule** at
`packages/nicegram-assistant-ios`, so its sources sit in this working
tree and local edits build immediately. Commits there belong to the assistant
repo and land through its own PR — or, from `extract-to-develop`, a direct
fast-forward push — **before** this repo bumps the pointer. See
`docs/nicegram/procedures/starting-a-feature.md`.

Two independent directions — don't conflate them:

- **Calling assistant features (host → assistant):** the Telegram shell invokes
  assistant code **directly** (import the assistant module and call it / its
  `Presenter`). Host-side dependencies are wired into the assistant once at
  launch via `NGEntryPoint.onAppLaunch(...)`.
- **`TelegramBridge` (assistant → host):** the abstraction the assistant uses to
  reach Telegram/host capabilities. **nicegram-ios provides the bridge
  implementations** (typically in `NGUtils`), injected through `NGEntryPoint`. It
  is dependency-injection *into* the assistant — NOT how the host calls assistant
  features.

## Two kinds of change in this repo

1. **Full features inside Telegram** — code that genuinely needs Telegram
   internals (chat UI, `Postbox`, `AccountContext`, navigation, ...).
2. **Call-sites into `nicegram-assistant-ios`** — thin hooks that invoke assistant
   features from the Telegram shell.

## Fixes of upstream bugs

**A change that fixes a bug in upstream Telegram code registers the fix when
it is written.** One file in `docs/nicegram/upstream-bug-fixes/`, from its
`TEMPLATE.md`: where the bug is and how it reproduces, our markers and files,
the paths and words an upstream fix would show in, and how to check that the
bug is gone without our fix. It is written with the change record — by the
plan's final task (`start-feature`), or by `fix-crash` step 6 for a crash —
because that is the moment the fix is in front of the writer; a registry
filled in later has gaps nobody can see.

`tg-merge` reviews every active entry at each merge. One that upstream
appears to have fixed, or that could not be read conclusively, goes to the
human: replace ours with upstream's, or keep ours and say why. A replaced fix
is removed in that merge and its entry is retired, and the merge's self-test
asks for the original bug once more, without our fix. A fix that leaves the
tree for any other reason — a revert — takes its entry with it: the entry is
deleted with the fix, because `retired` means replaced by upstream. **No fix
is replaced on a script's verdict**: the script lists signals, the human
decides.

## Prime directive: minimize upstream-merge conflicts

Whatever the change, choose the **highest** applicable option:

1. **Keep it out of Telegram code.** Put it in `nicegram-assistant-ios`, or in a
   brand-new **separate file** here (a new file never conflicts on merge). Bridge
   Telegram dependencies through `TelegramBridge`.
   That includes Telegram code that already calls an assistant API: when every
   caller should get the new behaviour, change what the API returns and leave the
   host line alone. WhiteBridge's ads gate lives in `GetWhitebridgeConfigUseCase`,
   not beside its three host callers.
2. **Add new code to an existing Telegram file**, wrapped in Nicegram markers.
3. **Modify an existing Telegram line** — last resort, with a marker above it.

Never leave an unmarked edit in Telegram code — the marker is what lets us
re-apply and audit our changes at the next merge. Exact marker syntax and the
`Signal` bridges live in `docs/nicegram/conventions/telegram-interop.md`.

## Where our code lives

- **`Nicegram/`** — our in-repo `NG*` modules (mainly `NGUtils`). See
  `docs/nicegram/conventions/nicegram-modules.md`.
- **`submodules/**/Nicegram/`** — whole new Nicegram files inside a Telegram
  submodule.
- **Marked blocks/lines across `submodules/**`** — inline integration.

## Rules that bind every change

- **Strings.** New Nicegram strings go in the assistant package's `en.lproj` files; their translations live in the SSOT. Nothing is translated by hand except the host's legacy `Telegram/Telegram-iOS/*/NiceLocalizable.strings` (`docs/nicegram/conventions/strings-and-translations.md`).
- **Web domains.** Written in one place, `Nicegram/NGWebDomains/web_domains.bzl`, and nowhere else, tests included (`docs/nicegram/conventions/web-domain.md`).
- **Conventions are read, not attached.** Before a spec, a plan or a change, read the documents under *What to read before you act* whose *Applies to* line covers the files it touches. Nothing loads them for you.
- **Subagents.** Never hand a subagent a summary of the conventions: name the files. Before a spec or plan is shown to the human, run the gate in `docs/nicegram/procedures/plan-conventions-gate.md`.
- **UI code.** Design system only, and no value without a source: nothing by eye, nothing from a screenshot (`docs/nicegram/procedures/designs-figma.md`).

## Newer APIs beat older deployment targets

When a newer system API makes the code clearly simpler, use it and mark that
feature `@available(iOS N, *)`, gating its entry point so older versions simply
do not see it. Clean, simple code outranks reaching older iOS versions. Do not
quietly hand-roll an uglier shape to preserve a floor.

Propose the trade-off and get agreement first — except `UIHostingConfiguration`
(iOS 16), which is pre-approved and is the prescribed UIKit-interop shape in
`presentation-layer.md`.

## Plans are test-first where tests are worth having

`packages/nicegram-assistant-ios` has a test target and a ~10-40s test loop, so
"this repo has no test framework" is no longer a reason to skip TDD. It was the
standing, never-negotiated excuse through the whole `CoreRemoteConfig`
migration, and it expired.

A plan task touching **pure logic** — a use case, parsing or mapping, a cache,
value resolution — states its test first and its implementation second, so the
implementer can watch it fail before making it pass. A task touching UI, DI
wiring, a `TelegramBridge` or network transport does not: a test there asserts a
mock and proves nothing, and the review rubric counts one as a defect.

See "Testing" in `packages/nicegram-assistant-ios/AGENTS.md` for the framework,
the run command, and the two ways a test run can look green without having run.

**Tests go in `packages/nicegram-assistant-ios` only.** This repository gets no
test target. `Tests/AllTests` already fails to build (it references a dangling
`//submodules/TgVoipWebrtc:TgCallsTests`), nothing runs app-side tests routinely,
and a plan that adds one here is adding infrastructure with no consumer. Host
changes are verified by `ci/verify-build.sh` and by reading the build's own
output — a generated entitlement, a generated source.

## Simplicity outranks completeness

Prefer the simple, clean implementation. When a requirement can only be met by
building something intricate — a bespoke mechanism, a workaround for a platform
limit, state threaded through several layers — **stop and propose the
trade-off** rather than building it quietly. We are often willing to give up the
requirement to keep the code simple: a reduced version of the affordance, the
affordance only where it is cheap to provide, or not shipping it at all.

The same goes for an edge case nobody asked about. A rare path — a second link
while the first is mid-flow, a repeat of something already under way — handled
with types, references or state of its own is a trade-off to put to the human,
not a default to build; the plain answer, doing what the first time did, is
often enough.

Gating a feature behind `@available(iOS N, *)` because the newer API is the
clean one is a standard instance of this, and so is showing a nicety only on the
OS versions where it costs nothing.

"The design says so" does not exempt a requirement from that conversation. A
mockup is a proposal about what the user sees, not a budget for how much
machinery we build to show it.

## Learning from review feedback

When the human gives feedback on a spec, a plan, or code, they may ask you to
**invoke the `learn-from-feedback` skill**. It applies the corrections and then
repairs whatever let each one through, so the same correction is not needed
twice.

**Never invoke it without the human's go-ahead.** Not all feedback should change
the instructions — corrections during brainstorming are the design converging,
not a rule failing. The human decides: they ask for it, or approve a code-review
or self-test reply that proposed it for an item
(`docs/nicegram/procedures/human-review.md`). The skill never commits an instruction
change without showing it for approval first.

Feedback on mockups in our Figma file is the exception: `edit-figma-design`
runs its own learning step, which offers after each approved round and writes
nothing without approval.

## Comments in our code

Comment only what the code cannot say — a non-obvious constraint, or a decision
a reader would otherwise undo. Do not restate the code, and do not doc-comment a
member whose name already says it. This holds for **every file we write**, in
both repositories and whatever the language: Swift, `BUILD`, `.bzl`, the
Fastfile, shell.

The second half is the one that gets skipped. A hook that looks redundant with
another carries its reason beside it: nb-delegation-client's
`continue userActivity` hook runs ahead of `openUrl` because `openUrl` drops a
link when no account is signed in. That reason sat only in the spec, so review
asked to delete the hook — no reader of the code opens the spec.

It **overrides** `CLAUDE.md`'s "Document public APIs with comments", which is
upstream Telegram's convention and stays in force for upstream code. Do not
restyle upstream comments — and the `// Nicegram …` markers are not commentary,
they are required by `telegram-interop` and stay whatever this says.

It lives here, not in a convention file under `docs/nicegram/conventions/`: no
file there gets opened for `Telegram/BUILD`, `Nicegram/**/*.bzl` and `ci/**` —
which is where the worst of it accumulated.

## Build and verify

    ci/generate-project.sh                              # generate the Xcode project and open it (a human's step)
    ci/generate-project.sh --no-open                    # ...generate only (scripts and agents)
    ci/verify-build.sh                                  # compile check (arm64 device by default; --sim for the simulator)
    (cd ci && ./build-to-testflight.sh "1.2.3 (456)")   # QA / TestFlight build

Run them from the repository root as written. The first three move to `ci/`
themselves. `build-to-testflight.sh` sources `./_env.sh`, so it needs `ci/` as
its working directory, and the subshell keeps that `cd` from outliving the
call: a `cd` may still hold in the commands that follow
(`docs/nicegram/procedures/entering-a-worktree.md`, step 2). A cold build
outlasts a single foreground call, so an agent runs the gate in the
background.

How the gate, the wrappers and the caches work is in `docs/nicegram/reference/build.md` and `docs/nicegram/reference/build-cache.md`.

## The feature lifecycle

A feature moves through the same sequence of stages regardless of size, each
one owned by a single skill and producing a fixed set of artifacts:

| stage | skill | artifacts |
|---|---|---|
| start | `start-feature` | worktree + branch in both repos, change record stub, spec, plan whose last task completes the change record, ticket → IN PROGRESS |
| implement | `subagent-driven-development`, in a fresh session that `start-feature` starts once the plan is approved (or from the prompt it prints, where the harness cannot) | code, `docs/nicegram/changes/<date>-<slug>.md`, the human's code review, then a self-test checklist the human runs on a device |
| refresh | `sync-from-develop` | merge commits in both repos |
| share early | `extract-to-develop` | the approved part of the feature as one commit per repo on develop, pushed directly; the feature branch re-synced |
| ship to QA | `build-to-testflight` | `build/{N}`, a TestFlight build, a change-record comment on each ticket, tickets → READY FOR QA, a Confluence row; for develop tickets never in a QA build, a stamp commit on develop, pushed directly |
| bug round | `fix-qa-bugs` | fix commits on the feature branch, a change-record delta, bug linked and → DEV COMPLETED |
| land | `merge-to-develop` | squash on develop in both repos, the change record re-posted at the freeze point, branches and worktree removed |
| upstream | `tg-merge` | its own branch + worktree, a `docs/nicegram/changes` record it writes but does not deliver, and a self-test checklist for its 🔴 features, and a decision — replace or keep — for every registered fix upstream appears to have fixed or left inconclusive |
| crashes | `triage-crashes` → `diagnose-crash` → `fix-crash` | the round's records, pushed straight to develop; per crash, a `feat/crash-<slug>` worktree holding its diagnosis and, when fixed, the fix, its change record and ticket → IN PROGRESS; landed by `merge-to-develop`, records-only straight to develop when not fixed |

**After the plan is approved, the session that planned runs no stage
itself: it starts each one in a fresh session and carries the words between
it and the human.** Today those are the implementation and the landing
(`start-feature`); a QA build and a bug round are run from the main clone,
in a session that has not entered a worktree.

**Between implement and ship to QA, the human reviews the code, then runs a
self-test.** The implementation session and `fix-crash` hand over for a code
review first; then they, and `tg-merge` at handover, end with a short checklist
the human runs on a real device: the main paths only, so that a broken task
never reaches QA and the human sees what changed for the user. At both stages
the human answers with an OK or a list, and a list is answered item by item,
changing nothing before the human approves. That procedure is owned by
`docs/nicegram/procedures/human-review.md`; how the checklist is written, by
`docs/nicegram/procedures/self-test-checklist.md`.

Ship to QA and the bug round form a loop that only `merge-to-develop` exits; an
upstream merge joins it rather than skipping it. Both are spelled out in
`docs/nicegram/procedures/building-for-qa.md`.

**Share early sits outside that loop, at any point between start and land.**
`extract-to-develop` lands the part of a feature that is useful on its own —
tooling, a shared component, a fix in code the feature passed through — on
`develop` ahead of the rest, after one approval, and merges `develop` back into
the feature. The feature itself carries on through the loop unchanged; only
`merge-to-develop` still marks it done.

How a feature starts: `docs/nicegram/procedures/starting-a-feature.md`. How it ships, lands and is verified: `docs/nicegram/procedures/building-for-qa.md`. Crashes: `docs/nicegram/procedures/crashes.md`.

## The dataroom protocol

`AGENTS.md` carries the Nicegram dataroom protocol: read `nicegram/dataroom`
before a task, record the work in it after. The text between its markers
belongs to the dataroom (`docs/operations/agent-protocol-block.md` there,
applied by its `scripts/agentops/adopt.py`), so never edit inside the markers;
a new version arrives as a replacement block. The dataroom's checks read the
block only from the root `AGENTS.md` and need a bare `@AGENTS.md` line in
`CLAUDE.md`, which is why it is not in this file.

In this repository the steps fall at fixed points of the lifecycle:

- **Before** is the first stage of the task: `start-feature`, `diagnose-crash`,
  `tg-merge`, or the start of a change that goes straight to `develop`.
- **After** is when the work lands on `develop` — `merge-to-develop`,
  `extract-to-develop` or a direct push — and not earlier: QA builds and bug
  rounds are part of their feature, not tasks of their own. Each repository
  the task changed gets its own work log entry naming its `develop` commit
  (the dataroom's rule: one entry per repository, the same slug with the
  repository's name in it), so a cross-repo feature writes one for
  `bitbucket:mobyrix/nicegram-ios` and one for
  `bitbucket:mobyrix/nicegram-assistant-ios`. Both are written under the
  approval the landing already asks for.
- A feature's `docs/kb/` record in the dataroom is taken from its change record
  in `docs/nicegram/changes/`, which stays the source of truth here.

The nightly audit reads `master` with `--first-parent`, so the block counts from
the next release on, and a release merge is covered when any entry names a
commit it brings in.

## Where each skill runs

**`start-feature`, `subagent-driven-development`, `sync-from-develop`,
`extract-to-develop` and `merge-to-develop` run inside the feature worktree —
`start-feature` until its landing stage, which it starts from the main clone;
`build-to-testflight` and `fix-qa-bugs` run from the main clone, in a session
that has not entered one.**

Each skill opens with its own `## Where this runs` section, carrying a probe that halts rather than guessing; that section is what a skill is executed against.

## Conventions

- Branch names are `feat/<slug>` in **both** repos, with no ticket key. The
  ticket goes only in the commit trailer (`Task: NCG-XXXX`).
- One spec and one plan, both in this repo under `docs/superpowers/`, with plan
  tasks tagged `[ios]` / `[assistant]`.
- Worktrees live under `.worktrees/`, which is listed in `.bazelignore`
  (a nested worktree copies the root BUILD files and Bazel would otherwise
  discover it as a package) and has its own entry in `.gitignore`.
- **When the assistant gains a new dependency**, re-resolve this repo's
  `Package.resolved` (`swift package resolve`) and commit it with the feature.
  This is the only case left that touches `Package.resolved`; ordinary code edits
  never do.

After every upstream merge, check the merge-watch files listed in `docs/nicegram/conventions/merge-watch.md`.

## What to read before you act

| Before you… | Read |
|---|---|
| write, plan or review code in this repository | the conventions below, the one whose *Applies to* line covers your files |
| work under `packages/**` | `packages/nicegram-assistant-ios/AGENTS.md` and its `docs/conventions/` |
| change the build, the `ci/` wrappers or the caches | `docs/nicegram/reference/build.md`, `docs/nicegram/reference/build-cache.md` |
| create or enter a worktree, start a feature | `docs/nicegram/procedures/starting-a-feature.md`, `docs/nicegram/procedures/entering-a-worktree.md` |
| write a spec or a plan | `docs/nicegram/procedures/plan-conventions-gate.md` |
| run, or edit, a skill or a procedure that names a harness capability — entering a worktree, running in the background, starting a fresh context | `docs/nicegram/harness/README.md` — the capabilities and what the skills keep of them; the file for the harness you run in is loaded with this file |
| hand over for review or a self-test | `docs/nicegram/procedures/human-review.md`, `docs/nicegram/procedures/self-test-checklist.md` |
| ship a QA build, land, verify | `docs/nicegram/procedures/building-for-qa.md` |
| take a crash | `docs/nicegram/procedures/crashes.md` |
| fix a bug in upstream Telegram code | `docs/nicegram/upstream-bug-fixes/TEMPLATE.md` |
| work from a Figma design | `docs/nicegram/procedures/designs-figma.md` |
| touch what a Telegram subsystem documents, or hit a platform oddity (ICU, keyboard windows, Swift 6.4 closures, iPhone Duo layout) | upstream's `CLAUDE.md`: its "Subsystem guides" list and the measured traps after it. Its Build and Testing sections describe upstream's setup, not ours |

### Conventions (`docs/nicegram/conventions/`)

Plain documents. Nothing loads them for you or for a subagent: read the ones
whose *Applies to* line covers the files a spec, a plan or a change touches.

- `telegram-interop.md` — editing `submodules/**`: marker syntax + SSignalKit
  bridges.
- `nicegram-modules.md` — `Nicegram/**` modules, `NGUtils`, resources.
- `swift-conventions.md` — Swift style for our code.
- `assistant-package.md` — `packages/**` — vendored submodule, read the
  assistant's own conventions in
  `packages/nicegram-assistant-ios/docs/conventions/`.
- `branding-overrides.md` — the watch app values that stay Nicegram through
  every upstream merge.

### The root `CLAUDE.md`

`CLAUDE.md` at the repo root is upstream Telegram's own file, not ours — except
for two fork-owned spots: the import block at the top that pulls in this
file, `AGENTS.md` and `docs/nicegram/harness/claude-code.md`, and the `<!-- Nicegram: … -->` build-values
marker comment near the top of the file, flagging that its Build section's
values are upstream's, not this fork's. The fork's own list for the watch app
is `docs/nicegram/conventions/branding-overrides.md`. Aside from those fork-owned spots,
`CLAUDE.md` stays the authority on the embedded watch app, the Postbox →
TelegramEngine refactor, and the tgcalls testbench — but its Build section's
cache dir, config path,
codesigning repo, and password source are upstream's own values and don't work
here; see "Build and verify" above for the ones that do. This file covers what the fork
adds.
