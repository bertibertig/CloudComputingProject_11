# Project Proposal — Self-Healing CI for PowerPC Game Ports, driven by our own MCP Server

**Course:** Cloud Computing, WS 2026 · **Group:** 11
**Team:** Sascha Bertleff (K11908754) · Raffaela Petershofer (k11920697) · Bhavesh Sahu (K12624024)
**Topic category:** AIOps with MCP in CI/CD — combines *Self-healing CI pipeline* and *Build your own MCP server for the pipeline*

## 1. Idea

We have four ongoing ports of Windows games to classic Mac OS 9 on PowerPC
(Jagged Alliance 2, Die Siedler IV, Red Alert 2, Thief). They are built with
the Retro68 cross-compiler. A fifth project, **macdbg**
(macppc-debug-interface), tests them from a modern PC. It deploys builds to
a PowerPC Mac and runs scripted autotests there, then collects logs and
screenshots. The Mac can be real hardware or a Mac OS 9 VM in QEMU. macdbg
already has a CLI and an MCP server.

Builds and tests break often: endianness bugs, missing Win32 API stubs,
case-sensitive includes, Retro68/GCC quirks, crashes that only show on the
PowerPC. Today nobody notices until the next manual test.

We build:

1. **A CI pipeline** (GitHub Actions) shared by the four ports and macdbg:
   cross-build in a Retro68 container, host unit tests, then a **PowerPC
   test stage through macdbg**. This stage runs on one of three test targets
   (section 3), from a QEMU VM started inside the CI job up to a real
   PowerBook.
2. **Our own MCP server, `pipeline-mcp`**, that exposes pipeline actions as
   tools: list failed runs, fetch logs (shortened to the failing step and
   compiler errors), download test artifacts (Mac logs, screenshots),
   re-run a job, trigger a build on a chosen test target.
3. **A self-healing agent**: when a run fails, a workflow starts an AI
   coding agent (OpenCode, model chosen in the config). It is connected to
   `pipeline-mcp`, the macdbg MCP server and the GitHub MCP server. It reads
   the failed run and the PowerPC logs, finds the root cause, pushes a fix
   branch, triggers CI on it and opens a pull request only when that run
   passes. A human reviews and merges.

**What is new in this project and what we reuse:** the ports and macdbg's
core (Mac agent, autotest runner, MCP server) exist already and are
Sascha's prior work. New for this course: the CI pipeline and its test
stages, the ephemeral QEMU runner, CI support in macdbg (headless mode,
JUnit and artifact output), `pipeline-mcp`, the self-healing agent and the
evaluation.

## 2. Scope

**In scope**

- Docker image with the Retro68 PowerPC toolchain, published to GHCR, so CI
  does not rebuild the toolchain (which takes about an hour).
- A reusable GitHub Actions workflow that all five repositories call.
  Stages: `build` (Retro68, PPC) → `unit` (host tests that need no game
  data) → `ppc-test` (macdbg autotest on a test target, see section 3).
- macdbg extensions for CI: start and stop the QEMU VM headless inside a
  job, wait until the Mac agent answers, write test results as JUnit XML and
  upload logs and screenshots as workflow artifacts.
- macdbg's own CI: Python tests, building the Mac agent with Retro68, and a
  smoke test of the agent in QEMU.
- `pipeline-mcp` (Python, MCP SDK, stdio and HTTP transport) with at least
  these tools: `list_runs`, `get_failed_jobs`, `get_job_log` (with error
  extraction), `get_test_artifacts`, `rerun_job`, `trigger_workflow` (with
  target `qemu-ci`, `qemu-vm` or `hardware`).
- An agent workflow triggered by `workflow_run` failure, with guardrails:
  works only on `ci-fix/*` branches, never pushes to `main`, at most 2
  attempts per failure, opens a PR only after a green run, labels the PR
  `ai-fix`. The agent may use the real-hardware target only with a human
  approval (GitHub environment protection).
- A catalog of at least 6 failures we break on purpose (compile error, link
  error, missing include case, failed unit test, broken workflow YAML, crash
  in the PowerPC autotest), and a measurement of which ones the agent fixes.
- A README that lets others reproduce the setup on a public demo fork.

**Out of scope**

- Uploading game data or Mac OS 9 images anywhere (copyright). Stages that
  need them run on our self-hosted runner only (section 3).
- Automatic merging. A human merges every PR.
- Mac OS X targets (macdbg's ssh backend is not tested yet).
- Deployment/CD.

## 3. PowerPC test targets

All three targets run the same macdbg autotest scripts; only the target
entry in macdbg changes.

| Target | Where | Runner | Use |
|---|---|---|---|
| `qemu-ci` | QEMU (`mac99`, G3, Mac OS 9.2.2) started inside the CI job from a fresh copy of the base image and thrown away afterwards | Self-hosted (`ppc`) | Every push. Reproducible, no shared state |
| `qemu-vm` | A long-running QEMU VM on our server | Self-hosted (`ppc`) | Faster (no boot), long scenarios, nightly |
| `hardware` | Real PowerBook G3 with the MacDbgAgent in the LAN | Self-hosted (`ppc`) | Before a release and on request; needs approval |

`build` and `unit` run on GitHub-hosted runners. Only `ppc-test` runs on
the self-hosted runner and gets the build from the earlier jobs as a
workflow artifact.

### Mac OS 9 image and game data

The Mac OS 9.2.2 system image is Apple's software, and the game data
belongs to the publishers. Neither may be uploaded anywhere: not to GitHub
(repository, Git LFS, packages, caches or artifacts) and not to a container
registry. We use our own licensed copies on our own machine only:

- **Runner:** a self-hosted GitHub Actions runner with the label `ppc` runs
  as an ephemeral Docker container on our Unraid home server. Each job
  starts in a fresh container.
- **Image:** the base image (4 GB sparse file, about 400 MB used) and the
  game data are mounted read-only into the runner container. Each job makes
  its own sparse working copy of the image (`tools/emu-os9.sh prepare`) and
  deletes it at the end.
- **What leaves the server:** only test results: JUnit XML, Mac logs and
  screenshots of our own builds, uploaded as workflow artifacts.
- **Security, because the repository is public:** `ppc-test` runs only on
  `push`, `workflow_dispatch` and the agent's `ci-fix/*` branches, never on
  pull requests from forks. Workflow runs from outside collaborators need
  approval. The runner container gets no other mounts and no secrets
  beyond its runner token.
- **Availability:** if the server is offline, `ppc-test` jobs wait in the
  queue and time out (`timeout-minutes`). `build` and `unit` are not
  affected. For the presentation we keep a recorded backup of the demo.
- **Reproducing it:** the README explains how to register a runner with the
  label `ppc` and pass one's own image through `EMU_BASE_IMAGE`. Everything
  else (`build`, `unit`, `pipeline-mcp`, the agent) works without an image.

## 4. Demo

1. Push a commit that breaks Siedler IV in a way only the PowerPC shows
   (for example a little-endian read in a file loader, which works in the
   x86 host build and fails on the big-endian Mac).
2. CI builds, the `ppc-test` stage boots a QEMU Mac inside the job, macdbg
   runs the autotest, the test fails and uploads the Mac log and a screenshot.
3. The agent calls `get_failed_jobs`, `get_job_log` and `get_test_artifacts`,
   reads the code, pushes a fix branch, calls `trigger_workflow` and opens a
   PR when the run is green.
4. We trigger the same test on the real PowerBook from an MCP client
   (OpenCode or Claude Code) and show it pass there too.

## 5. Architecture

```
 push ─▶ GitHub Actions (reusable workflow)
           build    Retro68 container            GitHub-hosted
           unit     host tests                   GitHub-hosted
           ppc-test macdbg autotest ──▶ qemu-ci  (fresh VM per job, self-hosted on Unraid)
                                    ──▶ qemu-vm  (VM on our server, self-hosted)
                                    ──▶ hardware (PowerBook G3, self-hosted, approval)
              │ failure (JUnit, Mac logs, screenshots as artifacts)
              ▼
         agent workflow (workflow_run: failed)
           OpenCode (headless) + LLM
              ├─ pipeline-mcp      GitHub Actions: runs, logs, artifacts, re-run, dispatch
              ├─ macdbg MCP        Mac targets: deploy, autotest, logs, screenshots
              └─ GitHub MCP        code, branches, pull requests
              ▼
         fix branch ─▶ CI green ─▶ pull request (label ai-fix) ─▶ human review
```

## 6. Milestones

| # | Date | Milestone | Done when |
|---|---|---|---|
| M0 | 02.12.2026 | Proposal | This file is on GitHub |
| M1 | 13.12.2026 | CI and MCP basics | Retro68 image on GHCR; Siedler IV and macdbg build in CI; self-hosted `ppc` runner on Unraid; macdbg boots QEMU headless in a job and runs one autotest; `pipeline-mcp` returns run lists and logs |
| M2 | 22.12.2026 | First self-heal | `ppc-test` stage with JUnit and artifacts on `qemu-ci`; agent turns one failure we broke on purpose into a PR; all `pipeline-mcp` tools work |
| M3 | 02.01.2027 | Feature freeze | All four ports use the reusable workflow; `qemu-vm` and `hardware` targets on the self-hosted runner; failure catalog done and run against the agent |
| M4 | 06.01.2027 | **Submission** | Results table (fixed / not fixed per failure and target), README to reproduce, all code on GitHub |
| M5 | 13.01.2027 | **Presentation** | Slides done, live demo rehearsed at least twice, recorded backup video of the demo |

Christmas break (24.12.–01.01.) is planned as buffer: only bug fixes and
running the failure catalog, no new features. If we fall behind, we cut in
this order: `hardware` target (show it live only), then the RA2 and Thief
ports, then the `qemu-vm` target. Siedler IV with `qemu-ci` and the
self-healing agent are the core and are not cut.

## 7. Responsibilities

Each of us owns one component. All three review each other's PRs and work
on the README and the presentation.

| Who | Owns | Tasks |
|---|---|---|
| **Sascha Bertleff** | CI pipeline, macdbg and the PowerPC test targets | Retro68 Docker image; reusable workflow; adding JA2, Siedler IV, RA2, Thief and macdbg; data-free unit tests per port; macdbg CI mode (headless QEMU, JUnit, artifacts); self-hosted runner, `qemu-vm` and `hardware` targets |
| **Raffaela Petershofer** | `pipeline-mcp` server | MCP server in Python; tools for GitHub Actions (runs, logs, error extraction, test artifacts, re-run, dispatch with target choice); unit tests with recorded API responses; Docker image; tool documentation |
| **Bhavesh Sahu** | Self-healing agent and evaluation | Agent workflow (`workflow_run`), OpenCode config with the three MCP servers, prompt and guardrails (branches, attempts, approval for `hardware`); failure catalog and scripts that break the build; measuring results; demo script |

Interfaces we agree on by M1: the tool names and JSON outputs of
`pipeline-mcp` (B ↔ C), the workflow, artifact and JUnit names (A ↔ B), and
which macdbg MCP tools the agent may call (A ↔ C).

## 8. Tools

GitHub Actions (hosted runners, self-hosted runner in Docker on Unraid, environments), GHCR, Docker,
Retro68, QEMU (`qemu-system-ppc`, Mac OS 9.2.2), macdbg, Python MCP SDK,
GitHub MCP server, OpenCode, an LLM provider set in the config (OpenRouter
or Anthropic).
