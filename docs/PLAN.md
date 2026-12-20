# Repository Quality Audit and Improvement Plan

**Status:** Active audit; baseline validation is incomplete.
**Last reviewed:** 2026-12-20
**Scope:** This checkout of llama.cpp and its project CI. Private host infrastructure is included only where it blocks validation.

## Purpose and limits

This plan turns the requested repository-wide audit into evidence-backed work with explicit gates. llama.cpp is a mature, multi-backend C/C++ project, not a web application. Web accessibility standards such as WCAG 2.1 apply only to the `tools/server` web UI and any other browser-facing surface; they do not define quality for the core library. A 99% coverage goal cannot be asserted until coverage is measured by language, component, and meaningful test type. Line coverage alone does not measure correctness, GPU/backend behavior, documentation completeness, or user-visible quality.

The checkout currently has extensive pre-existing local changes, including model fixture deletions, private benchmark/results material, scripts, service configurations, and `.claude` state. These are not presumed to be part of this audit and must be classified before any commit. No upstream PR, release, or deployment is in scope for a documentation-only audit. A release becomes applicable only after an intentional release artifact and its project release gates are established.

## Ranked gap assessment and execution queue

Ranking combines impact, dependency order, and whether work can be automated safely. P0 items protect evidence and unblock all later claims. A high-risk finding is not automatically a confirmed bug; verify intent and behavior before changing it.

| ID / priority | Gap and evidence | Next actionable task | Completion evidence / dependency |
|---|---|---|---|
| Q0 / P0 | The refreshed baseline inventory has 129 file paths: 9 tracked modifications (2 `.claude` state files and 7 docs/config files) and 120 untracked files grouped as `.audit` 52, docs 32, results 25, scripts 10, and one Vulkan host output. | Keep `.claude` state and raw benchmark outputs private; review the 10 scripts and 32 untracked docs/config paths against the user-requested benchmark/doc work, classify evidence files by provenance, and leave anything unclear untouched. | Each path group has an explicit disposition; only individually reviewed task-owned docs/scripts can be committed. Required before broad cleanup or staging. |
| Q1 / P0 | Existing `build/` CTest metadata names `llama-eval-callback`, whose source target and CTest registration exist under `examples/eval-callback`; the executable is absent from the existing build output. | Through admitted host capacity, build `llama-eval-callback` in an isolated build directory, inspect generated CTest registration, then run the callback tests. | Build/test logs determine whether this is only an unbuilt target or a clean-build issue. Do not report it as a source defect unless reproduced after building. |
| Q2 / P0 | GitForge chose a Cargo profile and Aegis lacks a llama.cpp admission profile; both requested local validation paths are currently unusable. | Ask the harness owner to provision a CMake/C++ GitForge profile and repository-scoped Aegis profile with bounded resources, explicit repo root, artifact receipt, and clean cancellation. Do not alter the Cargo profile or bypass the queue. | Each tool runs against this repo and yields a scoped receipt; failures remain blockers otherwise. Enables Q1 and CI follow-up. |
| Q3 / P1 | Initial `actionlint` run found 146 items across 37 workflow files, including custom runner labels, shellcheck diagnostics, and disabled/legacy workflows. After configuring known runner labels, narrowly documenting GitHub's newer `concurrency.queue` syntax, disabling the empty CANN workflow while retaining its source, and repairing confirmed workflow defects, current actionlint 1.7.12 reports 88 ShellCheck findings across 20 active workflows. | Continue reviewing embedded shell findings by semantics; do not blanket-quote argument lists or suppress ShellCheck. Continue the security/permissions review separately. | Workflow expression/syntax and runner-label diagnostics are resolved. Remaining findings: SC2046 44, SC2086 37, SC2016 5, SC2129 2. |
| Q4 / P1 | Hosted and self-hosted UI `Checks` jobs have `continue-on-error: true`. The setting was present in upstream commit `28123a393` when those jobs were introduced; separate E2E jobs do not have that setting. | Preserve the upstream advisory intent. Track UI typecheck/lint/client/unit outcomes as advisory until repository maintainers explicitly make them required. Keep the separately blocking UI/E2E jobs in the required CI set. | Intent confirmed from introducing commit. Fork default branch has an active `Safeguards` ruleset; inspect its required status checks before changing any job conclusion or name. |
| Q5 / P1 | No general C/C++ source coverage upload/instrumentation was found in workflow/CI search. Existing backend operation coverage is not source coverage; UI has a coverage dependency but no package script invoking it. | Complete config-wide coverage search; add isolated native coverage build/report and UI coverage command only where supported; establish baseline by component before a threshold. | Reports tied to exact revision, missing reports fail visibly, exclusions are reviewed, thresholds are measured and justified. Depends on Q1. |
| Q6 / P1 | UI E2E workflow exists but there is no target-revision pass record. Fork workflow dispatch returns HTTP 422, “Actions has been disabled for this repository,” although the permissions endpoint says enabled and workflow records are active. | Owner must enable workflows for this fork in GitHub's Actions tab. Then run hosted UI/E2E and native CPU workflows on the audited revision and capture receipts. | Captured run URL/receipt, revision, suite counts, retries, and failures; requires Q4 disposition and fork-level workflow enablement. |
| Q7 / P2 | The 99% goal is undefined across C++, Python, UI, docs, and hardware backends; a single percentage would conceal untested targets and low-value lines. | Define separate quality indicators: source line/branch/function coverage where meaningful; backend matrix coverage; mutation/fault detection sample; API contract and E2E pass rate; documentation link/build health; accessibility flow coverage. | Baselines and exclusions are published; target values are set per component after measurement. Depends on Q5/Q6. |
| Q8 / P2 | Workflow security, permissions, action pinning, artifacts, concurrency, release gating, and `pull_request_target` have not been reviewed systematically. | Build a read-only workflow inventory; review trigger/permission and secret boundaries first, then pin/update strategy, cache/artifact provenance, and release/deploy conditions. | Findings mapped to concrete workflows and risk; changes pass workflow lint and security review. |
| Q9 / P2 | UI accessibility has not been measured. Automated tools alone cannot establish WCAG conformance. | Inventory key user flows; run axe-based scans and keyboard checks on those flows; manually inspect focus, names, contrast, zoom/reflow, error announcements, and at least one screen-reader path. | Report tested route/component/viewport/browser combinations, findings, fixes, and untested areas; no conformance claim beyond evidence. |
| Q10 / P2 | Architecture, API/ABI, backend lifecycle, error recovery, and resource-boundary review has not been completed. | Map source ownership and critical paths, then inspect only high-risk boundaries with tests and documented failure semantics. | Each finding identifies impact, owning component, regression test, and either fix or named external blocker. |
| Q11 / P1 | `ci/run.sh` deletes prior `$OUT/*.log`, `$OUT/*.exit`, and `$OUT/*.md` files and deletes/recreates repository-root `build-ci-debug` and `build-ci-release`. It downloads test assets under `models-mnt` but does not delete that directory. | Fixed output cleanup quoting so paths with spaces remain safe. Keep full CI isolated from this dirty checkout; before a local full run, use a disposable worktree/source copy and preflight that the supplied output/mount paths and reserved build directories are run-owned. | No user output is damaged by unquoted path splitting; destructive CI remains limited to its explicit output folder and named build directories. |
| Q12 / P1 | Benchmark helpers failed static lint: ShellCheck found top-level `local` declarations and a malformed variable expression; Ruff found Python style/exception/mode findings. The master runner also had a default assignment that attempted to execute `false`. | Fixed the confirmed shell runtime defects, clarified quick-mode behavior, made shebang tools executable, split optional CLI flags into arrays, replaced unsafe formatting, and narrowed network/response exception handling. | Static gates now pass: ShellCheck on benchmark shell scripts, Ruff on benchmark Python scripts, `bash -n` per shell file, and Python AST parse. Live host/model behavior remains unverified and is tracked separately. |
| Q13 / P2 | `docs/TASKS.md` is dated 2026-07-21 and still describes Qwen3.6 work as ~15% complete, while later RTX benchmark result docs exist and current local plans include Qwen4 work. | The document now marks its status as historical and links to the active audit and Fedora Qwen4 plan. Continue matching individual old tasks against dated raw results and current hardware/model scope; carry unresolved work forward with evidence and rationale. | Historical progress is not presented as current. Full item-by-item reconciliation remains open; every benchmark claim must link to actual data and every unrun experiment must be explicit. |
| Q14 / P1 | `rtx5060ti-live-check.py` generated a synthetic red image for vision checks, contrary to the no-simulated-data requirement. | Changed vision mode to require an actual image path, infer its MIME type, and ask a content question; future live checks can use the repository’s real `tools/mtmd/test-1.jpeg` image. | Code and lint checks pass. Do not claim vision qualification until a real permitted request completes and the result is reviewed. |
| Q15 / P0 | The concurrency benchmark summed per-client rates, which can count queued work more than once, and named that sum aggregate throughput. It also reported requested tokens instead of actual completion tokens. | Changed aggregation to sum reported `predicted_n` tokens and divide by measured concurrent wall time in the concurrency and live-check helpers. | Static checks pass; validate the metric with real multi-client requests and confirm interrupted/failed requests contribute only actual generated tokens. |
| Q16 / P1 | `docs/RTX5060TI-RESULTS.md` reports 47–48/52 on its current quality probe, while `rtx5060ti-quality-bench.sh` includes mostly elementary arithmetic/factual tasks. This creates a ceiling and weak discrimination for model-quality regressions. | Reconcile available authentic benchmark material (including the MMLU and HumanEval research/results in `.audit`) by source/version/license/hash; define a held-out difficult set with answerable scoring, contamination controls, per-domain breakdown, and paired config runs. | The benchmark is sourced, reproducible, non-saturated, and reports quality with uncertainty alongside throughput/latency. Never fabricate tasks, completions, scores, or missing data. |
| Q17 / P0 | GitHub API reports `aliasfoxkde/llama.cpp` is **public**, although prior audit notes treated it as a private fork. A manual marker scan of the pushed benchmark helpers found no credential-like value or private-network address, but several personal home-directory defaults and stale external helper paths. | Home paths were replaced with `$HOME`; matrix, quality, and KV sweeps now default to helpers shipped in this repository. Keep raw `.audit`, `results`, and `.claude` content out of commits. Confirm repository visibility with the owner before changing it. | Current public visibility is recorded accurately; no raw benchmark result or `.claude` state is published. Visibility change remains an owner decision because it can affect external access. |
| Q18 / P1 | Fedora's API proxy endpoint on port 8082 was unreachable from this workspace on 2026-12-20; SSH returned connection refused. The 2026-12-15 Basalt observation is stale. | Restore network/service access and repeat a read-only model/version/config/status check before any benchmark or service action. | Current `Turbo` model ID, engine version, pack hash, config, and queue state are observed directly and captured without secrets. |
| Q19 / P0 | GitHub Actions dispatch for `ui.yml` and `build-cpu.yml` was rejected with HTTP 422 because workflows are disabled on this fork. The API reports repository actions permissions enabled and workflow definitions active; fork workflow activation is a separate control. | Enable fork workflows from the Actions tab before running hosted checks. Do not treat active workflow records or `permissions.enabled=true` as evidence that runs can execute. | A dispatch succeeds and completes with a run receipt for the audited commit; otherwise keep CI/E2E validation blocked. |

### Execution order

1. **Q0** first: protect existing user work and keep an auditable scope.
2. **Q2** unblock managed validation, while inventorying workflow evidence without running heavy jobs.
3. **Q1** produce a clean native build/test baseline; record specific failure ownership.
4. **Q3-Q4** finish workflow ShellCheck triage while preserving the intentionally advisory UI check jobs and the active default-branch safeguards ruleset.
5. **Q5-Q7** establish meaningful coverage and E2E baselines before setting targets.
6. **Q8-Q10** complete security, accessibility, and architecture reviews; fix verified issues in small batches.
7. **Final gate:** rerun affected checks and required CI on the final revision; classify every finding and keep the goal open while blockers remain.

### Repeatable validation units

Run each unit on one recorded revision and preserve its logs/exit status. The workspace admission gate takes precedence over the commands shown here; a command that is blocked must be recorded as blocked, not retried outside admission.

| Unit | Project command / check | Required output |
|---|---|---|
| Source control baseline | `git status --porcelain=v1 --untracked-files=all`; `git diff --check`; path-group inventory | Revision, file counts by tracked/untracked state and path group, classification owner, and whitespace result. Never publish raw secrets or `.claude` runtime history. |
| Workflow validation | `actionlint -oneline .github/workflows/*.yml` | actionlint 1.7.12 currently exits 1 with 88 embedded ShellCheck findings across 20 active workflows; no remaining syntax/expression/runner-label errors. Full output: `/tmp/llama-actionlint-current.txt`. |
| Native CPU CI | `bash ./ci/run.sh <run-owned-results-dir> <run-owned-mount-dir>` from an isolated disposable source checkout only | Configure/build/CTest logs and exit codes, target/backend/toolchain summary, downloaded model identity/hash, and cleanup receipt. `ci/run.sh` deletes fixed build directories and matching log/status/Markdown files in the supplied output directory. |
| Callback regression | In the isolated checkout, run `cmake -S . -B build-audit -DLLAMA_BUILD_TESTS=ON -DLLAMA_BUILD_EXAMPLES=ON`; then `cmake --build build-audit --target llama-eval-callback` and `ctest --test-dir build-audit --output-on-failure -R '^test-eval-callback'` | Build receipt, model download/hash result, command output, and exit status. Source registration already exists. |
| Server scenarios | In the isolated checkout, run `cmake --build build-audit --target llama-server`, then `./tools/server/tests/tests.sh` with the documented cache and timeout controls | Server binary revision, Python environment, scenario count, model hashes/cache identity, pass/fail/skip counts, and logs. |
| UI static/unit/E2E | `npm ci`; `npm run check`; `npm run lint`; `npm run test:client -- --run`; `npm run test:unit -- --run`; `npm run test:ui -- --run`; `npm run test:e2e` in `tools/ui` | Node version, lockfile hash, browser version, suite counts and failures. UI check job is currently non-blocking; E2E job has a separate workflow result. |
| Coverage baseline | Native instrumented build plus supported `llvm-cov`/`gcov` report; Vitest coverage configuration/report after verifying project config | Source coverage by component and metric, exact revision, exclusions and uninstrumented components. There is no current aggregate coverage gate. |
| Security/pattern scan | Aegis repository-scoped scan through managed admission | Scanner/ruleset version, scanned revision/path scope, exclusions, redacted findings and receipt. An unavailable profile is a blocker, not a pass. |
| GitForge quality run | Repository-aware CMake/C++ profile, not the current Cargo fallback | Job profile/version, repo revision, exact commands, resource/runner identity, logs/artifacts and terminal receipt. |

## Initial evidence and open blockers

| Area | Observed evidence | Status / next proof |
|---|---|---|
| Git state | Branch `feature/apu-benchmarks-2026` tracks `origin/feature/apu-benchmarks-2026`; HEAD at this audit pass is `d59977151`. Refreshed `git status --porcelain --untracked-files=all` reports 129 paths: 9 tracked modifications and 120 untracked files. | Open: classify each path group before staging. Preserve private state, raw results, and unexplained work. |
| GitForge | `gitforge check --changed` attempted a Rust quality gate, could not find `Cargo.toml`, fell back to the full workspace, then Cargo format failed and host admission denied full clippy/tests (exit 75). | Blocked / not a valid llama.cpp result. Configure or select a project-aware GitForge profile before retrying. |
| GitHub Actions lint | `actionlint -oneline .github/workflows/*.yml` returned 146 findings across 37 workflow files. Categories include runner labels not declared to actionlint, embedded shellcheck warnings, and syntax diagnostics. | Open: baseline contains existing findings; triage by workflow and validate custom runner labels with repository configuration before changes. |
| Aegis | Local CLI requires managed admission. No llama.cpp-compatible fixed workspace scan profile was found in the available queue profiles. A profile-based MCP scan attempt did not produce a scan receipt. | Blocked: obtain a supported admitted profile or add one through the harness owner; do not bypass admission. |
| CTest build tree | Existing `build/` has `LLAMA_BUILD_EXAMPLES=ON` and `LLAMA_BUILD_TESTS=ON`; `examples/eval-callback/CMakeLists.txt` defines both `llama-eval-callback` and its tests. The executable has not been built in that tree. | Open: admitted build and run the target before diagnosing the missing executable. |
| Coverage | Repository workflows and CMake test inventory have not yet been fully mapped to a language/component coverage report. | Open: identify current coverage jobs and establish a reproducible baseline before setting enforcement thresholds. |
| Coverage instrumentation search | Search of `.github/workflows`, `ci`, top-level CMake, tests, and server tests found no general C/C++ coverage instrumentation or upload. `test-backend-ops --show-coverage` reports operation-test mappings; UI dependencies include `@vitest/coverage-v8`, but `tools/ui/package.json` exposes no coverage script. | High-priority gap: confirm with full config inventory, including Vitest configuration, then define component reports and CI uploads. Do not treat backend-op mapping coverage as source coverage. |
| UI CI failure policy | `.github/workflows/ui.yml` and `ui-self-hosted.yml` set the `Checks` job to `continue-on-error: true`; this permits typecheck/lint/client/unit failures without failing that job. | Needs intent check: determine whether non-blocking status is deliberate. If not, remove the job-level escape hatch and verify branch-protection/check-name impact. |
| Workflow inventory | There are 48 active `.yml` workflows. UI CI defines typecheck, lint, client/unit tests, UI tests, and E2E, but no local run has been recorded in this audit. | Open: define required vs optional jobs and validate results for the target revision. |
| Benchmark helper lint | `shellcheck scripts/benchmarks/*.sh`, `ruff check scripts/benchmarks/*.py`, per-file `bash -n`, and Python `ast.parse` pass after targeted repairs. | Static lint complete for this directory; runtime and benchmark semantics still require actual host/model qualification. |
| Benchmark input integrity | The vision live-check helper previously created a synthetic image; it now requires a real image path and reports that path in its JSON result. | Static checks pass; no inference request has been made. |
| Aggregate throughput | Concurrency helpers now compute aggregate tokens/sec from actual generated token counts divided by whole-workload wall time; sum of per-client reported rates remains a separate diagnostic. | Static checks pass; live concurrent results have not yet been gathered or compared. |
| Benchmark task ledger | `docs/TASKS.md` reports ~15% progress from July 2026 and contains pending phases that may conflict with November/December measurements and the newer Qwen4 plan. | Open: reconcile line-by-line to dated results and preserve unresolved experiments as pending rather than claim completion. |
| Accessibility | No application-specific WCAG audit has been completed. | Open only for browser-facing UI: inventory user flows, run automated checks, then manual keyboard/screen-reader review. |
| Release/deployment | No release-ready change or release qualification is part of this audit yet. | Not applicable now. Do not create a tag/release or deploy merely to satisfy a checklist. |

## Phased task list

Statuses: **DONE** means supported by the evidence in this plan; **IN PROGRESS** means work has started; **BLOCKED** requires an external capability or admission; **TODO** has not been completed. Status is not a claim that all repository defects are fixed.

### Phase 0 - Protect and classify the checkout

- [x] Record current branch, HEAD, and configured fork tracking.
- [x] Identify that substantial worktree changes predate this audit.
- [x] Produce a path-level status inventory: 129 paths (9 tracked modifications; 120 untracked files). Groups recorded in Q0.
- [x] Review the task-owned benchmark scripts and Fedora qualification plan; fix verified static issues and keep raw/unrelated local material out of commits.
- [x] Restore deleted tracked `models/` test fixtures after proving active tests referenced 71 missing vocab/template assets and the template suite dynamically covers all templates in the directory.
- [x] Verify fixture restoration statically: zero referenced test assets are missing; 60 Jinja templates and 19 tokenizer vocabulary files are present.
- [ ] Inspect ignored/untracked files for secrets or credentials without publishing their contents; keep private operational material out of commits.
- [ ] Agree a commit boundary from evidence: only task-owned files may be staged; never use blanket `git add -A` in this checkout.
- [x] Confirm the origin and target branch immediately before the scoped pushes. The configured GitHub fork is public, and that visibility decision remains open in Q17.

**Exit gate:** every staged path is individually reviewed and attributable; no unrelated or sensitive local state is included.

### Phase 1 - Establish a trustworthy build and test baseline

- [ ] Read `ci/README.md`, `ci/run.sh`, top-level CMake test options, and workflow definitions; map local commands to CI jobs and supported backends.
- [ ] Capture toolchain, compiler, CMake, OS, CPU/GPU/backend availability, and build configuration used for each result.
- [ ] Create a clean build directory through the managed host admission mechanism and configure the default CPU target without deleting or overwriting existing builds.
- [ ] Build and run the existing `llama-eval-callback` target; the source registration exists, so distinguish an unbuilt executable from a clean-configure failure.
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
- [ ] For performance/quality comparisons, use sourced, versioned, licensed tasks with a held-out difficult split; report task-level outcomes and uncertainty, not just a saturated aggregate score.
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
- [x] Run static checks on benchmark helpers and repair lint-confirmed runtime/script issues; record the remaining hardware qualification boundary.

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
- [x] Review each scoped commit and its diff; keep pre-existing results, `.claude` state, and unrelated docs out of those commits.
- [ ] Update this task ledger with evidence, outcomes, and remaining blockers.
- [x] Commit only audit-owned files with the required `Assisted-by: Codex` trailer; never include pre-existing unrelated changes.
- [x] Push scoped changes only to the verified configured fork and requested branch. Do not push upstream or create a PR.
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
- [GitHub Actions concurrency documentation](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency) confirms current `queue: max` support and its constraints; [actionlint configuration](https://github.com/rhysd/actionlint/blob/main/docs/config.md) documents narrow per-file diagnostic ignores and custom runner labels.
- [actions/setup-python action metadata](https://github.com/actions/setup-python/blob/main/action.yml) defines supported inputs. The sanitizer workflow's former `pip-install` field was not one; dependencies now install in an explicit pip step.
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
| 2026-12-18 | Refreshed checkout inventory and audited deleted model test assets. | HEAD at pass start was `d59977151`; 129 file paths were present (9 tracked modifications, 120 untracked). Restored deleted tracked `models/` assets after confirming active tokenizer/chat tests referenced missing paths; no other worktree paths were changed. `git diff --check` passes. |
| 2026-12-18 | Rechecked callback CTest registration. | Source target and tests exist in `examples/eval-callback/CMakeLists.txt`; only its binary is absent from the old build tree. Diagnosis is pending an admitted build, not a confirmed code defect. |
| 2026-12-18 | Restored and cross-checked model test fixtures. | A static path check reports zero missing referenced assets (60 templates, 19 vocab files). No model/template fixture deletions remain. This is not a substitute for running the tokenizer/chat test suites. |
| 2026-12-18 | Audited benchmark helper syntax and lint. | Fixed top-level `local` declarations, malformed label parsing, master-runner default-mode failure, unused variables, argument splitting, and Python lint issues. ShellCheck, Ruff, per-file shell syntax, and Python AST checks pass. No live GPU/model commands were run; runtime qualification remains open. |
| 2026-12-18 | Removed generated vision input from benchmark helper. | Vision mode now reads a caller-supplied real image and identifies it in output; the repository contains `tools/mtmd/test-1.jpeg`. Lint and syntax checks pass; no model request was made. |
| 2026-12-18 | Corrected aggregate-throughput calculation in concurrency helpers. | Aggregate rate now uses actual generated `predicted_n` tokens divided by wall time across the concurrent workload. ShellCheck, Ruff, shell syntax, and Python AST checks pass; hardware measurement is still required. |
| 2026-12-18 | Repaired server sanitizer workflow configuration. | Removed unsupported `setup-python` `pip-install`, installed requirements explicitly, removed references to undefined matrix properties, passed `CMAKE_BUILD_TYPE`, and made the manually selected slow-test input run for the configured `RelWithDebInfo` matrix. actionlint now reports no workflow schema/expression errors; one safe `nproc` word-splitting warning was quoted. |
| 2026-12-18 | Re-ran actionlint after configuring repository runner labels and disabling the empty CANN workflow. | actionlint 1.7.12 reports 100 ShellCheck findings across 21 active workflows, with no remaining syntax, expression, or unknown-runner diagnostics. Shell findings remain unreviewed by design; complete per-rule counts are recorded in Q3. |
| 2026-12-18 | Repaired sanitizer and release workflow defects and reconciled historical benchmark task status. | Removed unsupported or undefined sanitizer workflow inputs; set the selected CMake build type and slow-test condition; removed unused Dawn variables; made TheRock archive selection explicit; avoided masked `pwd` failure; and guarded an empty Windows artifact glob. Marked `docs/TASKS.md` as historical and linked current plans. actionlint 1.7.12 now reports 88 remaining embedded ShellCheck findings across 20 active workflows; no schema/expression/runner-label findings remain. Benchmark ShellCheck, Ruff, shell syntax, Python AST, and diff whitespace checks pass. |
| 2026-12-20 | Checked GitHub workflow policy and remote fork state. | `aliasfoxkde/llama.cpp` is public; the `master` legacy protection endpoint returns 404, while an active `Safeguards` ruleset covers `~DEFAULT_BRANCH`, stable, and release branches. UI `continue-on-error` was present in upstream commit `28123a393`; E2E jobs remain blocking. No CI run exists for `f2a5fe229` because the workflows target `master` on push; manual dispatch is available. |
| 2026-12-20 | Re-audited the Fedora plan against current Basalt and llama.cpp references. | Basalt 0.7.3 documents `reasoning-budget-tokens` and `force-call-on-reopen`, but not llama.cpp's `--reasoning-budget-message`; Basalt 0.9 documents a separate `reasoning-wrap-up` option. Updated the Fedora plan to keep those settings in distinct runtime/version arms. SSH and `:8082` were unreachable from this workspace, so live state remains unverified. |
| 2026-12-20 | Repaired benchmark script defaults found during public-fork exposure review. | Replaced hard-coded user home paths with `$HOME`, pointed matrix/KV/quality sweeps at the helper scripts in this repository, and made the proxy patch script take both old and new model paths as arguments. ShellCheck, Ruff, `bash -n`, Python AST, and `git diff --check` pass. |
| 2026-12-20 | Tried requested hosted UI/E2E and CPU CI validation on the new revision. | `gh workflow run` for `ui.yml` and `build-cpu.yml` both returned HTTP 422: Actions disabled for this repository. GitHub's fork documentation confirms workflow execution must be enabled on a fork. No test run was created; owner enablement is required. |
| 2026-12-20 | Re-read destructive paths in `ci/run.sh`. | Corrected the audit record: the script deletes fixed build directories and matching files in the supplied output directory; it downloads into `models-mnt` without deleting that directory. Quoted output-directory cleanup expansions to preserve paths containing spaces. A full run remains gated on an isolated checkout and admitted build capacity. |
| 2026-12-20 | Verified final scoped commit and updated phase status. | `826d9fcf2` is present on `origin/feature/apu-benchmarks-2026`; its two-file diff is limited to `ci/run.sh` and this ledger and includes the required `Assisted-by: Codex` trailer. Hosted CI, admitted native build, Fedora live-state verification, and the GitHub visibility choice remain blocked or pending. |
