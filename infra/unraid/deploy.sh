#!/usr/bin/env bash
# Sets up the PowerPC test infrastructure on the Unraid server over SSH.
# Run from this PC; idempotent, each step can be repeated.
#
#   infra/unraid/deploy.sh dirs          create /mnt/user/ci/* with owner and modes
#   infra/unraid/deploy.sh image         copy image/ to the server and build ppc-test
#   infra/unraid/deploy.sh os-image      copy the Mac OS 9.2.2 base image (sparse)
#   infra/unraid/deploy.sh gamedata-s4   copy the Siedler IV game data
#   infra/unraid/deploy.sh qemu-vm       install and start the qemu-vm Compose project
#   infra/unraid/deploy.sh all           everything above, in this order
#
# Settings: UNRAID_HOST, EMU_BASE_IMAGE, S4_REPO, from local.env
# (see local.env.example) or the environment.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/env.sh"
need UNRAID_HOST
HOST=$UNRAID_HOST
CI=/mnt/user/ci
CI_UID=1100
OS_IMAGE=${EMU_BASE_IMAGE:-}
S4_REPO=${S4_REPO:-}
S4_BUNDLE="$S4_REPO/retro68/build-german-debug/S4PPC Bundle"
# Game data folders of the bundle (same list as S4_DATA_ITEMS in the port's
# tools/os9-emu.sh). Build outputs are not copied; each job brings its own.
S4_DATA_ITEMS="game.lib gfx.lib Config Gfx Snd Map Save Video Logo"
COMPOSE_DIR=/boot/config/plugins/compose.manager/projects/ppc-qemu-vm

remote() { ssh "$HOST" "$@"; }

dirs() {
    # images, gamedata, cache, vm, work, jobs: only the ci user (the
    # containers) and root can read them. The share itself is not exported.
    remote "set -e
        mkdir -p $CI/images $CI/gamedata $CI/cache $CI/vm $CI/work $CI/jobs $CI/infra $CI/secrets
        chown $CI_UID:$CI_UID $CI/images $CI/gamedata $CI/cache $CI/vm $CI/work $CI/jobs
        chmod 700 $CI/images $CI/gamedata $CI/cache $CI/vm $CI/work $CI/jobs $CI/secrets
        chown root:root $CI/secrets $CI/infra"
}

image() {
    rsync -a --delete "$HERE/image/" "$HOST:$CI/infra/image/"
    remote "docker build --build-arg CI_UID=$CI_UID -t ppc-test:latest $CI/infra/image"
}

os_image() {
    need EMU_BASE_IMAGE
    rsync -a --sparse "$OS_IMAGE" "$HOST:$CI/images/macos922.img"
    remote "set -e; cd $CI/images
        sha256sum macos922.img | cut -d' ' -f1 > macos922.img.sha256
        chown $CI_UID:$CI_UID macos922.img macos922.img.sha256
        chmod 400 macos922.img macos922.img.sha256"
}

gamedata_s4() {
    local item args=()
    need S4_REPO
    for item in $S4_DATA_ITEMS; do
        [[ -e "$S4_BUNDLE/$item" ]] && args+=("$S4_BUNDLE/$item")
    done
    remote "mkdir -p $CI/gamedata/s4"
    rsync -a --delete "${args[@]}" "$HOST:$CI/gamedata/s4/"
    remote "chown -R $CI_UID:$CI_UID $CI/gamedata/s4 && chmod -R go-rwx $CI/gamedata/s4"
}

qemu_vm() {
    remote "mkdir -p $COMPOSE_DIR"
    # /boot is FAT: no owners or modes, so copy the content only.
    ssh "$HOST" "cat > $COMPOSE_DIR/docker-compose.yml" < "$HERE/compose/qemu-vm/docker-compose.yml"
    remote "echo ppc-qemu-vm > $COMPOSE_DIR/name
        echo true > $COMPOSE_DIR/autostart
        docker compose -p ppc-qemu-vm -f $COMPOSE_DIR/docker-compose.yml up -d --force-recreate"
}

case "${1:-}" in
    dirs) dirs ;;
    image) image ;;
    os-image) os_image ;;
    gamedata-s4) gamedata_s4 ;;
    qemu-vm) qemu_vm ;;
    all) dirs; image; os_image; gamedata_s4; qemu_vm ;;
    *) sed -n '2,14p' "$0" >&2; exit 2 ;;
esac
