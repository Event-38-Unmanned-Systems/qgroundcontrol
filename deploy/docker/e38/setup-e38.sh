#!/usr/bin/env bash
#
# One-shot setup and first build of E38 Mission Control, run inside WSL Ubuntu.
# Safe to re-run: steps that are already done are skipped.
#
# Usage:
#   bash setup-e38.sh [--dir ~/qgroundcontrol] [--branch 4.2-Stable-E38] [--files <folder>]
#
#   --files  folder holding Dockerfile and build-e38.sh, used only if the repo
#            doesn't have deploy/docker/e38/ yet. Defaults to this script's folder.
#
# Example, with all files downloaded to Windows Downloads:
#   bash /mnt/c/Users/<you>/Downloads/setup-e38.sh
#
set -euo pipefail

REPO_URL="https://github.com/Event-38-Unmanned-Systems/qgroundcontrol.git"
BRANCH="4.2-Stable-E38"
DIR="$HOME/qgroundcontrol"
FILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="e38-qgc-builder"
# MAVLink with the VTOL type names this branch uses (see "Add remote ID" commit).
MAVLINK_COMMIT="4e7679241943f62a3f8f17c04ae70487b769a828"

while [ $# -gt 0 ]; do
    case "$1" in
        --dir)    DIR="$2"; shift 2 ;;
        --branch) BRANCH="$2"; shift 2 ;;
        --files)  FILES_DIR="$2"; shift 2 ;;
        -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die()  { printf '\n\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# --- 1. Sanity checks -------------------------------------------------------
step "Checking environment"
case "$DIR" in
    /mnt/*) die "Use a folder in your Ubuntu home (e.g. ~/qgroundcontrol), not a Windows drive: $DIR" ;;
esac

if ! command -v git >/dev/null 2>&1; then
    echo "Installing git (needs your Ubuntu password)"
    sudo apt-get update && sudo apt-get install -y git
fi

command -v docker >/dev/null 2>&1 || die "docker command not found.
  Start Docker Desktop, then in Settings > Resources > WSL integration turn on Ubuntu,
  click Apply & restart, close this window and open Ubuntu again."

docker info >/dev/null 2>&1 || die "Docker isn't responding.
  Make sure Docker Desktop is running (whale icon in the system tray) and that Ubuntu
  is turned on under Settings > Resources > WSL integration, then reopen Ubuntu."
echo "Docker OK"

# --- 2. Get the code --------------------------------------------------------
if [ -d "$DIR/.git" ]; then
    step "Using existing checkout in $DIR (branch: $(git -C "$DIR" branch --show-current))"
else
    step "Cloning $BRANCH into $DIR (several minutes)"
    git clone --recursive -b "$BRANCH" "$REPO_URL" "$DIR"
fi
cd "$DIR"

step "Updating submodules"
git submodule update --init --recursive

if [ "$(git rev-parse --is-shallow-repository)" = "true" ]; then
    git fetch --unshallow || true   # full history gives the right build number
fi

# --- 3. MAVLink version -----------------------------------------------------
MAV="libs/mavlink/include/mavlink/v2.0"
if grep -q MAV_TYPE_VTOL_TAILSITTER_QUADROTOR src/comm/QGCMAVLink.h \
   && ! grep -q MAV_TYPE_VTOL_TAILSITTER_QUADROTOR "$MAV/minimal/minimal.h"; then
    step "MAVLink submodule is too old for this branch; checking out ${MAVLINK_COMMIT:0:8}"
    git -C "$MAV" fetch origin "$MAVLINK_COMMIT"
    git -C "$MAV" checkout -q "$MAVLINK_COMMIT"
else
    step "MAVLink version OK"
fi

# --- 4. Docker build files --------------------------------------------------
D="deploy/docker/e38"
if [ ! -f "$D/Dockerfile" ] || [ ! -f "$D/build-e38.sh" ]; then
    step "Copying Docker build files from $FILES_DIR"
    [ -f "$FILES_DIR/Dockerfile" ] && [ -f "$FILES_DIR/build-e38.sh" ] || die "deploy/docker/e38 isn't in the repo,
  and $FILES_DIR doesn't have Dockerfile and build-e38.sh.
  Put them next to this script, or pass --files <folder that has them>."
    mkdir -p "$D"
    cp "$FILES_DIR/Dockerfile" "$FILES_DIR/build-e38.sh" "$D/"
    [ -f "$FILES_DIR/README.md" ] && cp "$FILES_DIR/README.md" "$D/"
fi
sed -i 's/\r$//' "$D/Dockerfile" "$D/build-e38.sh"   # in case they came via Windows

# --- 5. Builder image -------------------------------------------------------
step "Building the builder image (about 10 minutes the first time)"
docker build -t "$IMAGE" "$D"

# --- 6. AppImage ------------------------------------------------------------
step "Building E38 Mission Control (20-40 minutes the first time)"
docker run --rm --user "$(id -u):$(id -g)" -v "$PWD":/project/source "$IMAGE"

OUT="$DIR/build-docker/package/E38MissionControl-x86_64.AppImage"
[ -f "$OUT" ] || die "Build finished but $OUT is missing."

# --- 7. Copy to the Windows desktop ----------------------------------------
if command -v cmd.exe >/dev/null 2>&1 && command -v wslpath >/dev/null 2>&1; then
    WINPROFILE="$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"
    for DESK in "$(wslpath "$WINPROFILE")/Desktop" "$(wslpath "$WINPROFILE")/OneDrive/Desktop"; do
        if [ -d "$DESK" ]; then
            cp "$OUT" "$DESK/" && step "Copied AppImage to $DESK"
            break
        fi
    done
fi

step "Done: $OUT"
echo "To rebuild later:  cd $DIR && docker run --rm --user \"\$(id -u):\$(id -g)\" -v \"\$PWD\":/project/source $IMAGE"
