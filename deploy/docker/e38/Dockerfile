#
# E38 Mission Control (QGroundControl 4.2-Stable-E38) Linux build environment
#
# Build the image (the build context is just this folder):
#   docker build --platform linux/amd64 -t e38-qgc-builder deploy/docker/e38
#
# Build the app (run from the root of the qgroundcontrol checkout):
#   docker run --rm --platform linux/amd64 --user "$(id -u):$(id -g)" \
#       -v "$PWD":/project/source e38-qgc-builder
#
# Output: build-docker/package/E38MissionControl-x86_64.AppImage
#

# 20.04 matches upstream QGC 4.2 and keeps the glibc requirement low,
# so the AppImage runs on older field laptops too.
FROM ubuntu:20.04

ARG QT_VERSION=5.15.2
ARG QT_MODULES="qtcharts"
ARG AQT_VERSION="3.1.*"
ARG APPIMAGETOOL_URL=https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
ARG APPIMAGE_RUNTIME_URL=https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    QT_VERSION=${QT_VERSION} \
    QT_PATH=/opt/Qt \
    QMAKESPEC=linux-g++-64 \
    CCACHE_DIR=/ccache \
    APPIMAGE_EXTRACT_AND_RUN=1

ENV QT_DESKTOP=${QT_PATH}/${QT_VERSION}/gcc_64
ENV PATH=/usr/lib/ccache:${QT_DESKTOP}/bin:${PATH}

# Toolchain + QGC 4.2 build/runtime deps (same set as upstream deploy/docker,
# plus the libs Qt's xcb platform plugin needs to load).
RUN apt-get update && apt-get -y --quiet --no-install-recommends install \
        binutils \
        build-essential \
        ca-certificates \
        ccache \
        cmake \
        curl \
        file \
        git \
        libespeak-dev \
        libfontconfig1 \
        libfuse2 \
        libgl1-mesa-dev \
        libgstreamer-plugins-base1.0-dev \
        libgstreamer1.0-0 \
        libgstreamer1.0-dev \
        libsdl2-dev \
        libspeechd-dev \
        libssl-dev \
        libudev-dev \
        libxcb-icccm4 \
        libxcb-image0 \
        libxcb-keysyms1 \
        libxcb-randr0 \
        libxcb-render-util0 \
        libxcb-shape0 \
        libxcb-xinerama0 \
        libxcb-xkb1 \
        libxkbcommon-x11-0 \
        locales \
        make \
        patchelf \
        pkg-config \
        python3 \
        python3-pip python3-dev desktop-file-utils \
        rsync \
        squashfs-tools \
        wget \
        zlib1g-dev \
    && locale-gen en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*

# Qt 5.15.2 desktop kit via aqtinstall (pinned to the 3.x CLI; the old
# `aqt install` syntax in deploy/docker/install-qt-linux.sh no longer exists).
RUN pip3 install --no-cache-dir "aqtinstall==${AQT_VERSION}" \
    && aqt install-qt --outputdir ${QT_PATH} linux desktop ${QT_VERSION} gcc_64 -m ${QT_MODULES} \
    && rm -rf /root/.cache aqtinstall.log \
    && qmake --version

# appimagetool, pre-extracted so it runs without FUSE inside the container,
# plus the AppImage runtime so packaging needs no network later.
RUN mkdir -p /opt && cd /opt \
    && wget -nv -O appimagetool.AppImage "${APPIMAGETOOL_URL}" \
    && wget -nv -O appimage-runtime-x86_64 "${APPIMAGE_RUNTIME_URL}" \
    && chmod +x appimagetool.AppImage \
    && ./appimagetool.AppImage --appimage-extract >/dev/null \
    && mv squashfs-root appimagetool \
    && rm appimagetool.AppImage \
    && T="$(find /opt/appimagetool -type f -name appimagetool | head -n 1)" \
    && ln -sf "${T:-/opt/appimagetool/AppRun}" /usr/local/bin/appimagetool \
    && chmod -R a+rX /opt/appimagetool && appimagetool --version

COPY build-e38.sh /usr/local/bin/build-e38.sh
# Strip CRLF in case this folder was checked out on Windows with autocrlf.
RUN sed -i 's/\r$//' /usr/local/bin/build-e38.sh \
    && chmod 755 /usr/local/bin/build-e38.sh \
    && mkdir -p /ccache && chmod 777 /ccache

# Must be inside the source tree: custom/custom.pri computes the build
# number with `git --git-dir ../.git`, relative to the build directory.
WORKDIR /project/source
CMD ["/usr/local/bin/build-e38.sh"]
