# Self-Healing CI for PowerPC Game Ports

Cloud Computing, WS 2026, group 11.

We build a CI pipeline for four ports of Windows games to classic Mac OS 9
on PowerPC (Jagged Alliance 2, Die Siedler IV, Red Alert 2, Thief) and for
**macdbg**, the tool that tests them on a PowerPC Mac. When a run fails, an
AI agent reads the failed run and the Mac logs through our own MCP server,
`pipeline-mcp`, pushes a fix branch and opens a pull request once CI on that
branch passes. A human reviews and merges every PR.

The full plan, scope, and milestones are in
[PROPOSAL.md](PROPOSAL.md).

## Status

| Part | State |
|---|---|
| PowerPC test infrastructure on the Unraid server (`qemu-ci`, `qemu-vm`) | Works, started by hand over SSH ([infra/unraid](infra/unraid/README.md)) |
| Retro68 Docker image on GHCR | Not started |
| Reusable GitHub Actions workflow (`build` → `unit` → `ppc-test`) | Not started |
| Self-hosted `ppc` runner | Not started |
| `pipeline-mcp` server | Not started |
| Self-healing agent workflow | Not started |
| Failure catalog and evaluation | Not started |
| `hardware` target (PowerBook G3) | Not started; reached through macdbg directly |

## How it fits together

```
 push ─▶ GitHub Actions (reusable workflow)
           build    Retro68 container            GitHub-hosted
           unit     host tests                   GitHub-hosted
           ppc-test macdbg autotest ──▶ qemu-ci  (fresh VM per job, self-hosted)
                                    ──▶ qemu-vm  (long-running VM, self-hosted)
                                    ──▶ hardware (PowerBook G3, needs approval)
              │ failure: JUnit, Mac logs, screenshots as artifacts
              ▼
         agent workflow (workflow_run: failed)
           OpenCode + LLM, connected to
              pipeline-mcp   runs, logs, artifacts, re-run, dispatch
              macdbg MCP     deploy, autotest, logs, screenshots on the Mac
              GitHub MCP     code, branches, pull requests
              ▼
         ci-fix/* branch ─▶ CI green ─▶ PR (label ai-fix) ─▶ human review
```

## Repository layout

| Path | What |
|---|---|
| [PROPOSAL.md](PROPOSAL.md) | Project proposal |
| [infra/unraid/](infra/unraid/README.md) | Docker image `ppc-test` (QEMU ppc, hfsutils, macdbg), the `qemu-ci` and `qemu-vm` targets, and `deploy.sh` that sets them up on the server |

Directories for the workflow, `pipeline-mcp` and the agent are added as
those parts are built.

## Running the PowerPC tests

You need an SSH-reachable Docker host (for example Unraid), your own licensed
Mac OS 9.2.2 image and, for the Siedler IV test, your own game data and a
build of the port.

```bash
cp infra/unraid/local.env.example infra/unraid/local.env
```

Fill in the server address and local paths, then set up the server:

```bash
infra/unraid/deploy.sh all
```

Run one autotest in a throw-away QEMU Mac (`qemu-ci`):

```bash
infra/unraid/run-s4.sh tests/autotest/m2-main-menu.txt
```

Results (Mac logs, autotest log, screenshots as PNG) land in `ppc-out/`.
Details, server layout and the `qemu-vm` target are in
[infra/unraid/README.md](infra/unraid/README.md).

## Mac OS 9 image and game data

The Mac OS 9.2.2 image belongs to Apple and the game data to the
publishers. Neither is in this repository, and neither may be uploaded to
GitHub (repository, LFS, packages, caches, artifacts) or to a container
registry. They stay on a private server, mounted read-only into the test
containers. Only test results of our own builds leave the server.
`local.env`, which holds the server address and local paths, is
git-ignored.

To reproduce the setup, bring your own image (`EMU_BASE_IMAGE`) and game
data. Everything that needs neither (`build`, `unit`, `pipeline-mcp`, the
agent) will work without them.

## Related repositories

- **macdbg** (macppc-debug-interface): deploys builds to a PowerPC Mac,
  runs scripted autotests and collects logs and screenshots; has a CLI and
  an MCP server.
- The four game ports, built with the Retro68 cross-compiler.
