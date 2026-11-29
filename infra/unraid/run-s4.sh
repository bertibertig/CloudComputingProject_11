#!/usr/bin/env bash
# Runs one Siedler IV PPC autotest in a fresh, throw-away QEMU Mac on the
# Unraid server (target "qemu-ci") and copies the results back.
#
#   infra/unraid/run-s4.sh [AUTOTEST_SCRIPT]   default tests/autotest/m2-main-menu.txt
#
# Uses the local Siedler4-PPC checkout and its existing build; nothing is
# built here. Results land in ppc-out/<job>/ (logs, S4AUTOTEST.log, PNGs).
# Exit status: 0 when the autotest passes.
#
# Settings: UNRAID_HOST, S4_REPO (local.env, see local.env.example),
# S4_BUILD_DIR, EMU_TIMEOUT, EMU_SCREENSHOTS.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/env.sh"
need UNRAID_HOST S4_REPO
HOST=$UNRAID_HOST
CI=/mnt/user/ci
CI_UID=1100
SCRIPT=${1:-tests/autotest/m2-main-menu.txt}
BUILD=${S4_BUILD_DIR:-$S4_REPO/retro68/build-german-debug}
JOB=s4-$(date +%Y%m%d-%H%M%S)
OUT=${OUT_DIR:-$HERE/../../ppc-out/$JOB}
J=$CI/jobs/$JOB

[[ -f "$S4_REPO/$SCRIPT" ]] || { echo "not found: $S4_REPO/$SCRIPT" >&2; exit 2; }
[[ -f "$BUILD/S4PPC.bin" ]] || { echo "no build in $BUILD" >&2; exit 2; }

echo "job $JOB: uploading repo scripts and build"
ssh "$HOST" "mkdir -p $J/repo $J/build $J/out $CI/work/$JOB"
# Only what the test needs: tools and test scripts, never game files.
rsync -a --exclude __pycache__ "$S4_REPO/tools" "$S4_REPO/tests" "$HOST:$J/repo/"
rsync -a "$BUILD/S4PPC.bin" "$BUILD/S4PPC Bundle/S4Fonts.dat" "$BUILD/S4PPC Bundle/S4Cursors.dat" \
    "$BUILD/S4PPC Bundle/S4ExeData.dat" "$BUILD/S4PPC Bundle/options.cfg" "$HOST:$J/build/"
ssh "$HOST" "chown -R $CI_UID:$CI_UID $J $CI/work/$JOB"

status=0
echo "job $JOB: running $SCRIPT"
ssh "$HOST" "docker run --rm --name ppc-$JOB --network none --cap-drop ALL \
    --security-opt no-new-privileges --memory 2g --cpus 2 \
    -e EMU_TIMEOUT=${EMU_TIMEOUT:-240} -e EMU_SCREENSHOTS=${EMU_SCREENSHOTS:-5} \
    -v $J/repo:/job/repo:ro -v $J/build:/job/build:ro \
    -v $CI/gamedata/s4:/gamedata:ro -v $CI/images:/images:ro \
    -v $CI/cache:/cache -v $CI/work/$JOB:/work -v $J/out:/out \
    ppc-test:latest s4-emu-job '$SCRIPT'" || status=$?

mkdir -p "$OUT"
rsync -a "$HOST:$J/out/" "$OUT/"
ssh "$HOST" "rm -rf $J $CI/work/$JOB"
echo "job $JOB: results in $OUT (exit $status)"
exit $status
