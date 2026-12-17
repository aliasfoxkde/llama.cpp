# Repository Quality Audit and Improvement Plan

**Status:** Active audit; baseline validation is incomplete.
**Last reviewed:** 2026-12-17
**Scope:** This checkout of llama.cpp and its project CI. Private host infrastructure is included only where it blocks validation.

## Purpose and limits

This plan turns the requested repository-wide audit into evidence-backed work with explicit gates. llama.cpp is a mature, multi-backend C/C++ project, not a web application. Web accessibility standards such as WCAG 2.1 apply only to the `tools/server` web UI and any other browser-facing surface; they do not define quality for the core library. A 99% coverage goal cannot be asserted until coverage is measured by language, component, and meaningful test type. Line coverage alone does not measure correctness, GPU/backend behavior, documentation completeness, or user-visible quality.

The checkout currently has extensive pre-existing local changes, including model fixture deletions, private benchmark/results material, scripts, service configurations, and `.claude` state. These are not presumed to be part of this audit and must be classified before any commit. No upstream PR, release, or deployment is in scope for a documentation-only audit. A release becomes applicable only after an intentional release artifact and its project release gates are established.

## Initial evidence and open blockers

| Area | Observed evidence | Status / next proof |
|---|---|---|
| Git state | Branch `feature/apu-benchmarks-2026` tracks `origin/feature/apu-benchmarks-2026`; HEAD `8a11684c0`. Numerous pre-existing modifications, deletions, and untracked files are present. | Open: classify every path against this task before staging. Preserve unknown user work. |
| GitForge | `gitforge check --changed` attempted a Rust quality gate, could not find `Cargo.toml`, fell back to the full workspace, then Cargo format failed and host admission denied full clippy/tests (exit 75). | Blocked / not a valid llama.cpp result. Configure or select a project-aware GitForge profile before retrying. |
| GitHub Actions lint | `actionlint -oneline .github/workflows/*.yml` returned 146 findings across 37 workflow files. Categories include runner labels not declared to actionlint, embedded shellcheck warnings, and syntax diagnostics. | Open: baseline contains existing findings; triage by workflow and validate custom runner labels with repository configuration before changes. |
| Aegis | Local CLI requires managed admission. No llama.cpp-compatible fixed workspace scan profile was found in the available queue profiles. A profile-based MCP scan attempt did not produce a scan receipt. | Blocked: obtain a supported admitted profile or add one through the harness owner; do not bypass admission. |
| CTest build tree | `ctest --test-dir build -N` references `build/bin/llama-eval-callback`, which is absent; no matching source target/file was found. | Open: use a clean, admitted configure/build to determine whether this is stale build metadata or a real CMake test-registration defect. |
| Coverage | Repository workflows and CMake test inventory have not yet been fully mapped to a language/component coverage report. | Open: identify current coverage jobs and establish a reproducible baseline before setting enforcement thresholds. |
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
