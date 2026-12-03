#!/usr/bin/env bash
#
# Builds E38 Mission Control inside the e38-qgc-builder image and packages it
# as an AppImage. Expects the qgroundcontrol checkout mounted at /project/source.
#
# Environment overrides:
#   BUILD_TYPE   StableBuild (default) | DailyBuild
#   JOBS         parallel make jobs (default: nproc)
#   BUILD_DIR    build dir name inside the source tree (default: build-docker)
#   CLEAN=1      wipe the build dir first
#   SKIP_APPIMAGE=1  only compile (leaves the release in BUILD_DIR/staging)
#
set -euo pipefail

SRC=/project/source
BUILD_TYPE="${BUILD_TYPE:-StableBuild}"
JOBS="${JOBS:-$(nproc)}"
BUILD_DIR="${SRC}/${BUILD_DIR:-build-docker}"

APP_NAME="E38 Mission Control"
APP_FILE="E38MissionControl"
BINARY="CustomQGroundControl"      # TARGET in custom/custom.pri
ICON_NAME="CustomAppIcon"          # custom/res/Images/CustomAppIcon.png

# Running with --user <host uid> leaves HOME unset/unwritable; give git a home
# and let it read a checkout owned by a different uid.
export HOME="${HOME:-/tmp}"
[ -w "$HOME" ] || export HOME=/tmp
git config --global --add safe.directory '*'

if [ ! -f "${SRC}/qgroundcontrol.pro" ]; then
    echo "error: mount the qgroundcontrol checkout at ${SRC} (-v \"\$PWD\":${SRC})" >&2
    exit 1
fi
cd "${SRC}"

if [ ! -f libs/mavlink/include/mavlink/v2.0/common/common.h ] || [ ! -f src/GPS/Drivers/src/gps_helper.h ]; then
    echo "==> Submodules missing, initialising"
    git submodule update --init --recursive
fi

if grep -q $'\r' qgroundcontrol.pro custom/deploy/qgroundcontrol-start.sh 2>/dev/null; then
    echo "warning: source has Windows (CRLF) line endings. Re-clone with" >&2
    echo "         'git clone --config core.autocrlf=false ...' (or clone inside WSL)." >&2
fi

if [ "$(git rev-parse --is-shallow-repository 2>/dev/null)" = "true" ]; then
    echo "warning: shallow clone - the build number in the version string will be wrong." >&2
    echo "         run 'git fetch --unshallow' on the host for a correct version." >&2
fi

[ "${CLEAN:-0}" = "1" ] && rm -rf "${BUILD_DIR}"
mkdir -p "${BUILD_DIR}"

# Keep the compiler cache in the build folder (on your disk, owned by you),
# so rebuilds are fast without any extra docker flags.
export CCACHE_DIR="${BUILD_DIR}/.ccache"
mkdir -p "${CCACHE_DIR}"
cd "${BUILD_DIR}"

echo "==> qmake (${BUILD_TYPE})"
# AirMap's SDK download is gone (the service shut down), so build without it.
qmake -r "${SRC}/qgroundcontrol.pro" CONFIG+=installer CONFIG+="${BUILD_TYPE}" DEFINES+=DISABLE_AIRMAP

echo "==> make -j${JOBS}"
make -j"${JOBS}"
ccache -s 2>/dev/null | head -n 8 || true

if [ "${SKIP_APPIMAGE:-0}" = "1" ]; then
    echo "==> Done (release in ${BUILD_DIR}/staging)"
    exit 0
fi

STAGING="${BUILD_DIR}/staging"
if [ ! -x "${STAGING}/${BINARY}" ]; then
    echo "error: ${STAGING}/${BINARY} not found after build" >&2
    exit 1
fi

echo "==> Assembling AppDir"
APPDIR="$(mktemp -d)/${APP_FILE}.AppDir"
mkdir -p "${APPDIR}/usr/lib/x86_64-linux-gnu"

rsync -a --exclude='*.cpp' --exclude='*.h' --exclude='*.o' \
      --exclude='CMake*' --exclude='*.cmake' --exclude='package' \
      "${STAGING}/" "${APPDIR}/"

# SDL2 isn't on every desktop install; bundle the one we linked against.
# (Upstream's script downloads a 2014 Debian .deb that is no longer hosted.)
cp -L /usr/lib/x86_64-linux-gnu/libSDL2-2.0.so.0 "${APPDIR}/usr/lib/x86_64-linux-gnu/"

# Qt 5.15.2 only loads OpenSSL 1.1, which Ubuntu 22.04+ no longer ships.
# Without it every HTTPS request (terrain tiles, maps) fails with
# SslHandshakeFailedError. Bundle 20.04's copy; AppRun puts this dir on
# LD_LIBRARY_PATH so Qt's dlopen finds it.
cp -L /usr/lib/x86_64-linux-gnu/libssl.so.1.1 /usr/lib/x86_64-linux-gnu/libcrypto.so.1.1 \
      "${APPDIR}/usr/lib/x86_64-linux-gnu/"

# custom/deploy/qgroundcontrol-start.sh already sets LD_LIBRARY_PATH/QML paths
# and launches CustomQGroundControl.
sed 's/\r$//' "${SRC}/custom/deploy/qgroundcontrol-start.sh" > "${APPDIR}/AppRun"
chmod +x "${APPDIR}/AppRun"
cp "${SRC}/custom/res/Images/${ICON_NAME}.png" "${APPDIR}/${ICON_NAME}.png"
cp "${SRC}/custom/res/Images/${ICON_NAME}.png" "${APPDIR}/qgroundcontrol.png"  # start script copies this to ~/.icons

# appimagetool wants exactly one .desktop at the AppDir root.
rm -f "${APPDIR}"/*.desktop
cat > "${APPDIR}/${APP_FILE}.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=${APP_NAME}
GenericName=Ground Control Station
Comment=Event38 UAS ground control station
Icon=${ICON_NAME}
Exec=AppRun
Terminal=false
Categories=Utility;
EOF

echo "==> appimagetool"
mkdir -p "${BUILD_DIR}/package"
OUT="${BUILD_DIR}/package/${APP_FILE}-x86_64.AppImage"
ARCH=x86_64 appimagetool --no-appstream --runtime-file /opt/appimage-runtime-x86_64 "${APPDIR}" "${OUT}"
rm -rf "$(dirname "${APPDIR}")"

echo "==> Built ${OUT#${SRC}/}"
