# PowerPC test infrastructure on Unraid

Runs PowerPC test jobs for the game ports on our Unraid home server, in
Docker, without uploading anything copyrighted. Not connected to GitHub
Actions yet; jobs are started from a PC over SSH.

| Part | What |
|---|---|
| `image/` | Docker image `ppc-test` (Debian 12): `qemu-system-ppc`, hfsutils, Python 3, macdbg `v0.3.2`, and the job scripts in `image/bin/` |
| `run-s4.sh` | Target **`qemu-ci`**: one Siedler IV autotest in a fresh QEMU Mac that is thrown away afterwards |
| `compose/qemu-vm/` | Target **`qemu-vm`**: a Mac OS 9.2.2 VM that keeps running, with MacDbgAgent, reachable from the LAN |
| `macdbg/targets.json` | macdbg target entry for the `qemu-vm` Mac |
| `deploy.sh` | Sets everything up on the server over SSH |
| `local.env.example` | Template for the git-ignored `local.env` (server address, local paths) |

## Server layout (`/mnt/user/ci`, share on the cache SSD, not exported)

| Path | Owner, mode | Content |
|---|---|---|
| `images/` | 1100, 700 (files 400) | `macos922.img` (own licensed Mac OS 9.2.2, HFS, 4 GB sparse) and its SHA-256 |
| `gamedata/s4/` | 1100, 700 | Siedler IV game data folders (own licensed GOG copy) |
| `cache/` | 1100, 700 | base image with the Siedler IV data already copied in (one per data version) |
| `vm/` | 1100, 700 | working disk of the `qemu-vm` Mac |
| `jobs/`, `work/` | 1100, 700 | per-job input and scratch space, deleted after each job |
| `infra/` | root | build context of the image |
| `secrets/` | root, 700 | empty for now (later: GitHub runner token) |

Containers run as user 1100 (`ci`), with all capabilities dropped and
`no-new-privileges`. Test jobs run with `--network none`; QEMU's user-mode
network inside the container still works.

## Setup

Requirements: SSH key access as root to the Unraid server, the `ci` share,
the Compose Manager plugin (for `qemu-vm`). Server address and local paths
go into the git-ignored `infra/unraid/local.env`:

```bash
cp infra/unraid/local.env.example infra/unraid/local.env   # fill it in
infra/unraid/deploy.sh all
```

Steps one by one: `dirs`, `image`, `os-image` (from `EMU_BASE_IMAGE`),
`gamedata-s4` (from the build bundle in `S4_REPO`), `qemu-vm`.

## Target `qemu-ci`: one throw-away test run

```bash
infra/unraid/run-s4.sh tests/autotest/m2-main-menu.txt
```

1. Uploads the port's `tools/` and `tests/` and the existing build
   (`S4PPC.bin`, the three `.dat` files, `options.cfg`) to `jobs/<job>/`.
2. Starts a `ppc-test` container. It builds the bundle from the read-only
   game data and the build files, copies the cached data image (the first
   run copies the game data in, about 30 s), and runs the port's own
   `tools/os9-emu.sh deploy`, `run` and `collect`.
3. Copies `ppc-out/<job>/results/` back: `S4PPC-Debug.log`,
   `S4AUTOTEST.log`, `emulator.log`, the autotest's shots and QEMU screen
   dumps as PNG.
4. Exit status 0 when the autotest log says `result=pass`.

`EMU_TIMEOUT` (default 240 s) is how long the Mac runs; `EMU_SCREENSHOTS`
the number of QEMU screen dumps. The port's `collect` prints
`ffmpeg: command not found` for each autotest shot; the job converts those
shots itself, so the message is harmless.

## Target `qemu-vm`: a Mac that keeps running

Container `ppc-qemu-vm` (Compose project `ppc-qemu-vm`, starts with the
array). Ports on the server: 2121 agent, 2122–2129 passive FTP, 1984
LaunchAPPL, 5909 VNC (no password; LAN only).

```bash
UNRAID_ADDR=<server address> MACDBG_TARGETS=infra/unraid/macdbg/targets.json \
  PYTHONPATH=<macppc-debug-interface checkout> python3 -m macdbg status
```

Start again from the base image: stop the container, delete
`/mnt/user/ci/vm/qemu-vm.img`, start it.

## Not done yet

- GitHub Actions runner (needs a token in `secrets/`), the reusable
  workflow and the other ports.
- `hardware` target (the PowerBook is reached through macdbg directly).
