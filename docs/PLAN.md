# Repository Quality Audit and Improvement Plan

**Status:** Active audit; baseline validation is incomplete.
**Last reviewed:** 2026-12-18
**Scope:** This checkout of llama.cpp and its project CI. Private host infrastructure is included only where it blocks validation.

## Purpose and limits

This plan turns the requested repository-wide audit into evidence-backed work with explicit gates. llama.cpp is a mature, multi-backend C/C++ project, not a web application. Web accessibility standards such as WCAG 2.1 apply only to the `tools/server` web UI and any other browser-facing surface; they do not define quality for the core library. A 99% coverage goal cannot be asserted until coverage is measured by language, component, and meaningful test type. Line coverage alone does not measure correctness, GPU/backend behavior, documentation completeness, or user-visible quality.

The checkout currently has extensive pre-existing local changes, including model fixture deletions, private benchmark/results material, scripts, service configurations, and `.claude` state. These are not presumed to be part of this audit and must be classified before any commit. No upstream PR, release, or deployment is in scope for a documentation-only audit. A release becomes applicable only after an intentional release artifact and its project release gates are established.

## Ranked gap assessment and execution queue

Ranking combines impact, dependency order, and whether work can be automated safely. P0 items protect evidence and unblock all later claims. A high-risk finding is not automatically a confirmed bug; verify intent and behavior before changing it.

| ID / priority | Gap and evidence | Next actionable task | Completion evidence / dependency |
|---|---|---|---|
| Q0 / P0 | 158 worktree entries are present: this scoped plan edit plus 157 pre-existing paths whose provenance is not established. Some include deleted vocab/model fixtures and local experiment artifacts. | Generate a path-only status inventory with file type, tracked/untracked state, and diff summary; classify every pre-existing path as prior user work, generated result, private local state, or unresolved. Never inspect secrets into logs or stage unclassified files. | Reviewed inventory; unresolved paths remain untouched. Required before any broad commit or cleanup. |
| Q1 / P0 | Existing `build/` CTest metadata names a callback executable absent from the source and binary paths. | Through admitted host capacity, configure a new isolated CPU build directory; inspect generated CTest registration; build the target set; run `ctest --test-dir <new-build> -N`, then relevant tests. | Configure/build/test logs identify stale old metadata vs a reproducible CMake registration defect. Required before interpreting current test inventory. |
| Q2 / P0 | GitForge chose a Cargo profile and Aegis lacks a llama.cpp admission profile; both requested local validation paths are currently unusable. | Ask the harness owner to provision a CMake/C++ GitForge profile and repository-scoped Aegis profile with bounded resources, explicit repo root, artifact receipt, and clean cancellation. Do not alter the Cargo profile or bypass the queue. | Each tool runs against this repo and yields a scoped receipt; failures remain blockers otherwise. Enables Q1 and CI follow-up. |
| Q3 / P1 | `actionlint` reports 146 findings over 37 workflows; default runner-label validation does not know this repository’s custom runner labels. Some findings are shellcheck warnings; some are syntax diagnostics. | Capture diagnostics by workflow and category; compare runner labels with actual repository runner configuration; fix confirmed syntax/security defects first, then shell quoting where semantics are preserved; configure known custom labels for lint. | Zero unexplained errors; accepted exceptions are narrow and documented; actionlint passes at pinned/reproducible version. Do not blanket-suppress findings. |
| Q4 / P1 | UI `Checks` jobs in hosted and self-hosted workflows have `continue-on-error: true`; therefore check-job failures may not fail overall workflow status. | Determine whether this is an intentional advisory job. If checks should gate merges, remove the job-level setting in both workflows and inspect repository required-check configuration; retain non-blocking behavior only with explicit rationale. | Demonstrated workflow conclusion and confirmed required-check policy. Avoid making check names or required-status behavior worse. |
| Q5 / P1 | No general C/C++ source coverage upload/instrumentation was found in workflow/CI search. Existing backend operation coverage is not source coverage; UI has a coverage dependency but no package script invoking it. | Complete config-wide coverage search; add isolated native coverage build/report and UI coverage command only where supported; establish baseline by component before a threshold. | Reports tied to exact revision, missing reports fail visibly, exclusions are reviewed, thresholds are measured and justified. Depends on Q1. |
| Q6 / P1 | UI E2E workflow exists, but this audit has no target-revision pass record. | Run typecheck, lint, unit/client/UI/E2E against the same revision via CI or an equivalent admitted runner; inspect why the checks job is non-blocking before treating green workflow as proof. | Captured run URL/receipt, revision, suite counts, retries, and failures; requires Q4 disposition. |
| Q7 / P2 | The 99% goal is undefined across C++, Python, UI, docs, and hardware backends; a single percentage would conceal untested targets and low-value lines. | Define separate quality indicators: source line/branch/function coverage where meaningful; backend matrix coverage; mutation/fault detection sample; API contract and E2E pass rate; documentation link/build health; accessibility flow coverage. | Baselines and exclusions are published; target values are set per component after measurement. Depends on Q5/Q6. |
| Q8 / P2 | Workflow security, permissions, action pinning, artifacts, concurrency, release gating, and `pull_request_target` have not been reviewed systematically. | Build a read-only workflow inventory; review trigger/permission and secret boundaries first, then pin/update strategy, cache/artifact provenance, and release/deploy conditions. | Findings mapped to concrete workflows and risk; changes pass workflow lint and security review. |
| Q9 / P2 | UI accessibility has not been measured. Automated tools alone cannot establish WCAG conformance. | Inventory key user flows; run axe-based scans and keyboard checks on those flows; manually inspect focus, names, contrast, zoom/reflow, error announcements, and at least one screen-reader path. | Report tested route/component/viewport/browser combinations, findings, fixes, and untested areas; no conformance claim beyond evidence. |
| Q10 / P2 | Architecture, API/ABI, backend lifecycle, error recovery, and resource-boundary review has not been completed. | Map source ownership and critical paths, then inspect only high-risk boundaries with tests and documented failure semantics. | Each finding identifies impact, owning component, regression test, and either fix or named external blocker. |

### Execution order

1. **Q0** first: protect existing user work and keep an auditable scope.
2. **Q2** unblock managed validation, while inventorying workflow evidence without running heavy jobs.
3. **Q1** produce a clean native build/test baseline; record specific failure ownership.
4. **Q3-Q4** repair workflow lint and resolve whether UI checks are allowed to be advisory.
5. **Q5-Q7** establish meaningful coverage and E2E baselines before setting targets.
6. **Q8-Q10** complete security, accessibility, and architecture reviews; fix verified issues in small batches.
7. **Final gate:** rerun affected checks and required CI on the final revision; classify every finding and keep the goal open while blockers remain.

## Initial evidence and open blockers

| Area | Observed evidence | Status / next proof |
|---|---|---|
| Git state | Branch `feature/apu-benchmarks-2026` tracks `origin/feature/apu-benchmarks-2026`; current HEAD `771882338` records Basalt 0.8.0 experiment results. `git status --porcelain` reports 158 entries: this scoped plan edit plus 157 pre-existing modifications, deletions, and untracked files. | Open: classify every pre-existing path before staging. Preserve unknown user work. |
| GitForge | `gitforge check --changed` attempted a Rust quality gate, could not find `Cargo.toml`, fell back to the full workspace, then Cargo format failed and host admission denied full clippy/tests (exit 75). | Blocked / not a valid llama.cpp result. Configure or select a project-aware GitForge profile before retrying. |
| GitHub Actions lint | `actionlint -oneline .github/workflows/*.yml` returned 146 findings across 37 workflow files. Categories include runner labels not declared to actionlint, embedded shellcheck warnings, and syntax diagnostics. | Open: baseline contains existing findings; triage by workflow and validate custom runner labels with repository configuration before changes. |
| Aegis | Local CLI requires managed admission. No llama.cpp-compatible fixed workspace scan profile was found in the available queue profiles. A profile-based MCP scan attempt did not produce a scan receipt. | Blocked: obtain a supported admitted profile or add one through the harness owner; do not bypass admission. |
| CTest build tree | `ctest --test-dir build -N` references `build/bin/llama-eval-callback`, which is absent; no matching source target/file was found. | Open: use a clean, admitted configure/build to determine whether this is stale build metadata or a real CMake test-registration defect. |
| Coverage | Repository workflows and CMake test inventory have not yet been fully mapped to a language/component coverage report. | Open: identify current coverage jobs and establish a reproducible baseline before setting enforcement thresholds. |
| Coverage instrumentation search | Search of `.github/workflows`, `ci`, top-level CMake, tests, and server tests found no general C/C++ coverage instrumentation or upload. `test-backend-ops --show-coverage` reports operation-test mappings; UI dependencies include `@vitest/coverage-v8`, but `tools/ui/package.json` exposes no coverage script. | High-priority gap: confirm with full config inventory, including Vitest configuration, then define component reports and CI uploads. Do not treat backend-op mapping coverage as source coverage. |
| UI CI failure policy | `.github/workflows/ui.yml` and `ui-self-hosted.yml` set the `Checks` job to `continue-on-error: true`; this permits typecheck/lint/client/unit failures without failing that job. | Needs intent check: determine whether non-blocking status is deliberate. If not, remove the job-level escape hatch and verify branch-protection/check-name impact. |
| Workflow inventory | There are 48 active `.yml` workflows. UI CI defines typecheck, lint, client/unit tests, UI tests, and E2E, but no local run has been recorded in this audit. | Open: define required vs optional jobs and validate results for the target revision. |
| Accessibility | No application-specific WCAG audit has been completed. | Open only for browser-facing UI: inventory user flows, run automated checks, then manual keyboard/screen-reader review. |
| Release/deployment | No release-ready change or release qualification is part of this audit yet. | Not applicable now. Do not create a tag/release or deploy merely to satisfy a checklist. |

## Phased task list

Statuses: **DONE** means supported by the evidence in this plan; **IN PROGRESS** means work has started; **BLOCKED** requires an external capability or admission; **TODO** has not been completed. Status is not a claim that all repository defects are fixed.

### Phase 0 - Protect and classify the checkout

- [x] Record current branch, HEAD, and configured fork tracking.
- [x] Identify that substantial worktree changes predate this audit.
- [ ] Produce a path-level inventory separating audit-owned edits, prior user work, generated results, local state, and unexplained changes.
- [ ] Inspect ignored/untracked files for secrets or credentials without publishing their contents; keep private operational material out of commits.
- [ ] Agree a commit boundary from evidence: only task-owned files may be staged; never use blanket `git add -A` in this checkout.
- [ ] Confirm the origin is the intended private fork and that the target branch remains the requested branch immediately before any push.

**Exit gate:** every staged path is individually reviewed and attributable; no unrelated or sensitive local state is included.

### Phase 1 - Establish a trustworthy build and test baseline

- [ ] Read `ci/README.md`, `ci/run.sh`, top-level CMake test options, and workflow definitions; map local commands to CI jobs and supported backends.
- [ ] Capture toolchain, compiler, CMake, OS, CPU/GPU/backend availability, and build configuration used for each result.
- [ ] Create a clean build directory through the managed host admission mechanism and configure the default CPU target without deleting or overwriting existing builds.
- [ ] Resolve the missing `llama-eval-callback` CTest registration/artifact discrepancy from clean configuration evidence.
- [ ] Run relevant CPU unit and integration tests; record exact command, exit status, test count, skips, and logs.
- [ ] Inventory GPU/backend tests and hardware requirements. Run only when the appropriate hardware and admitted capacity are available; label unrun backend coverage explicitly.
- [ ] Validate server/API and Python tests separately from core C++ tests, including expected user-visible behavior and negative cases.
- [ ] Add or repair only demonstrated defects, following project contribution policy and existing architecture.

**Exit gate:** clean configuration succeeds; all applicable local test groups have a recorded result; every failure is fixed or has an owner and explicit external blocker.

### Phase 2 - Measure coverage and improve tests by risk

- [ ] Map current coverage instrumentation and CI upload/report jobs for C/C++, Python, server/UI, and scripts.
- [ ] Produce a baseline report by component with line, branch where available, and function coverage; document excluded generated/vendor/platform-specific code.
- [ ] Identify uncovered high-risk behavior: parsers, model metadata, tensor/backend dispatch, memory/error paths, server lifecycle, tool calls, and serialization.
- [ ] Add focused tests for demonstrated gaps, including boundary, malformed-input, regression, and failure-path cases.
- [ ] Assess mutation testing or equivalent fault-detection checks on a bounded representative subset before making it a required CI gate.
- [ ] Set realistic component-specific thresholds only after a measured baseline; ratchet thresholds upward without making unsupported claims about 99% repository-wide coverage.
- [ ] Ensure coverage uploads are tied to the exact tested revision and that missing reports fail visibly.

**Exit gate:** reproducible baseline and report; agreed per-component targets; no threshold is presented as achieved without a generated report.

### Phase 3 - CI/CD and GitHub Actions audit

- [ ] Inventory all active workflows, triggers, permissions, concurrency groups, runner classes, caches, artifacts, timeouts, and release conditions; separate disabled workflows from active ones.
- [ ] Run `actionlint` on active workflow YAML and review all diagnostics. Review action pinning, especially third-party actions, with maintainability and Dependabot/update policy in mind.
- [ ] Verify least-privilege `permissions`, fork-safe behavior, secret exposure boundaries, `pull_request_target` use, artifact provenance, and deployment/release protections.
- [ ] Map fast presubmit checks, required platform/backend matrix, scheduled/nightly jobs, release gates, and optional hardware jobs. Avoid duplicating expensive jobs without a demonstrated need.
- [ ] Check that workflow failures are actionable and that skipped or unavailable hardware coverage is distinguishable from a pass.
- [ ] Review CI patterns in PyTorch and vLLM for transferable ideas: layered fast/slow checks, shared lint configuration, clear contributor commands, and documentation validation. Adapt to llama.cpp’s CMake/backend matrix instead of copying another project’s stack.
- [ ] Reconcile GitForge with the repository: current `gitforge check --changed` is Rust-specific and is not a valid check here. Ask the harness owner for a supported CMake/C++ profile or a narrowly scoped adapter, then run and retain its receipt.
- [ ] Retry Aegis only through a supported managed workspace profile. Record scanner version, scope, exclusions, findings, and receipt; never infer “clean” from a failed or unavailable scan.

**Exit gate:** active workflow lint passes; security and permissions review is documented; GitForge and Aegis either produce valid repository-scoped results or remain explicit infrastructure blockers.

### Phase 4 - Linting, static analysis, and code health

- [ ] Inventory existing formatters, compiler warning levels, static analyzers, sanitizers, and per-language lint jobs before adding tools.
- [ ] Establish change-aware formatting and lint checks consistent with upstream style; do not mass-reformat legacy files as an audit shortcut.
- [ ] Run compiler warnings and available static analysis on changed and high-risk components; triage findings by reproducibility and severity.
- [ ] Use ASan/UBSan and other supported sanitizers on suitable CPU tests; use backend-specific tools only on supported hardware.
- [ ] Inspect complexity, duplication, ownership/lifetime, error handling, dead code, and layering where concrete defects or maintenance risks are found.
- [ ] Fix in small, reviewable units. Do not introduce broad architecture or style changes without a demonstrated need and user discussion.

**Exit gate:** all selected checks have exact versions/results and each actionable finding is fixed or tracked with rationale.

### Phase 5 - Documentation and accessibility

- [ ] Audit README, build/server docs, contributor guidance, backend docs, generated references, and docs navigation for stale commands, broken internal links, missing prerequisites, and conflicting advice.
- [ ] Add a reproducible documentation link/build check if the current CI has no equivalent and the repository’s documentation toolchain supports it.
- [ ] Keep hardware-specific procedures labeled with verified hardware/model/software versions and distinguish instructions from measured results.
- [ ] For the server web UI, inventory supported flows and evaluate WCAG 2.1 AA (AAA only where feasible and specified), including keyboard operation, focus order/visibility, accessible names, contrast, zoom/reflow, errors, and screen-reader output.
- [ ] Run automated accessibility checks and manual review; automated scans alone do not establish WCAG conformance. Do not apply web accessibility claims to CLI or core library code.
- [ ] Repair verified documentation/UI defects and add regression checks where maintainable.

**Exit gate:** documentation checks and the UI accessibility report state coverage, limitations, and unresolved issues; no blanket “AAA compliant” claim without a complete evaluation.

### Phase 6 - Architecture and operational boundaries

- [ ] Map core library, `ggml` backends, server, UI, bindings, tooling, and CI ownership boundaries using repository docs and source evidence.
- [ ] Review public API/ABI, backend registration, model loading, server request lifecycle, cancellation, resource limits, and failure recovery for concrete gaps.
- [ ] Document test ownership and the supported validation path for CPU and each maintained backend.
- [ ] Record external build infrastructure, hardware, credentials, and managed-queue dependencies; state exactly which claims remain unverified when unavailable.
- [ ] Avoid adding a new subsystem or duplicated architecture document where an existing project document can be improved.

**Exit gate:** findings are tied to components, user-visible impact, and maintainable fixes or explicit external blockers.

### Phase 7 - Final verification and delivery

- [ ] Re-run affected checks after each fix and the relevant clean build/test/CI subset on the final tree.
- [ ] Review the final diff for scope, generated files, secrets, accidental deletions, formatting, and documentation accuracy.
- [ ] Update this task ledger with evidence, outcomes, and remaining blockers.
- [ ] Commit only audit-owned files with the required `Assisted-by: Codex` trailer; never include pre-existing unrelated changes.
- [ ] Push only to the verified configured private fork and requested branch. Do not push upstream or create a PR.
- [ ] Create a GitHub release or deploy only if the work produces a qualified release artifact and the project’s release process calls for it; neither applies to this planning document alone.

**Exit gate:** final working tree and commit contents are reviewed; remote branch points to the audited commit; all outstanding items remain accurately listed.

## Recommended order and automation

1. Finish Phase 0 provenance inventory before staging anything.
2. Resolve the managed admission/profile mismatch for this non-Rust repository; this unblocks trustworthy Aegis and GitForge execution.
3. Establish a fresh CMake baseline and fix concrete source/build/test registration defects.
4. Map existing CI before adding checks; make fast checks deterministic and reserve hardware-heavy matrices for scheduled or dedicated runners where appropriate.
5. Measure coverage, then improve tests around risk and weak coverage. Do not optimize the percentage by excluding difficult code or adding assertion-free tests.
6. Audit Actions security, static analysis, docs, and browser UI in parallel only after their scopes and commands are known.
7. Fix confirmed defects in small batches; rerun affected gates after each batch and a full applicable gate at the end.
8. Review and deliver only scoped changes to the fork.

Automation candidates: a read-only workflow inventory/report; `actionlint` on workflow changes; CMake configure/build/test presets that match CI; component coverage report/upload with missing-report failure; docs link validation; UI accessibility checks on changed UI routes plus periodic manual evaluation; and a GitForge profile that understands CMake rather than Cargo. Each automation must use real project commands and produce reviewable receipts.

## Research references

- llama.cpp’s own [CI README](https://github.com/ggml-org/llama.cpp/blob/master/ci/README.md) describes its local CI entry points and runner expectations and remains authoritative for this repository.
- [PyTorch lint workflow](https://github.com/pytorch/pytorch/blob/main/.github/workflows/lint.yml) and [contributor guide](https://github.com/pytorch/pytorch/blob/main/CONTRIBUTING.md) demonstrate centralized linting and explicit contributor checks. Transfer the clarity and layered validation, not PyTorch-specific machinery.
- [vLLM contributor guide](https://github.com/vllm-project/vllm/blob/main/docs/contributing/README.md) documents its lint/test conventions; use it as a comparison point, not as a direct template for a CMake/C++ project.
- [llama.cpp release workflow](https://github.com/ggml-org/llama.cpp/blob/master/.github/workflows/release.yml) shows release work is gated on release conditions and build artifacts. A documentation plan does not meet those conditions.

## Audit log

| Date | Change / evidence | Result |
|---|---|---|
| 2026-12-17 | Replaced generic planning template with this repository-specific phased task ledger. | Complete; tasks remain open unless marked done. |
| 2026-12-17 | `gitforge check --changed` attempted. | Failed as an incompatible Rust gate (`Cargo.toml` absent); Cargo format failed and managed admission denied full workspace clippy/tests. No llama.cpp validation claim. |
| 2026-12-17 | Listed CTest inventory in existing `build/`. | Found a registered executable path absent from the build and source tree; cause awaits clean admitted configure/build. |
| 2026-12-17 | Ran `actionlint -oneline .github/workflows/*.yml`. | Exit 1; 146 findings across 37 workflow files. Includes custom runner labels, embedded shellcheck warnings, and syntax diagnostics. Full output is retained outside the repository at `/tmp/llama-actionlint-report.txt`; triage remains open. |
| 2026-12-17 | Attempted Aegis through available profile route. | No completed scan or receipt; profile/model capability unavailable. No clean-scan claim. |
| 2026-12-18 | Rechecked current checkout and coverage/test workflow configuration. | HEAD advanced to `771882338`; there are 157 pre-existing unclassified worktree entries plus this plan edit. Found no general native source-coverage instrumentation/upload in searched CI paths; UI CI jobs are explicitly non-blocking. Ranked next actions are above. |
