# E38 Mission Control – Docker build

Builds the `4.2-Stable-E38` branch (QGC 4.2, Qt 5.15.2, qmake, custom E38 plugin)
into a Linux AppImage. Everything runs inside the container; you only need Docker
on the host.

## Quick setup (Windows)

1. In PowerShell as Administrator, run `powershell -ExecutionPolicy Bypass -File .\setup-windows.ps1`.
   It installs WSL, Ubuntu and Docker Desktop, then prints the remaining manual steps.
2. In Ubuntu, run `bash setup-e38.sh`. It clones the repo, checks the MAVLink
   version, builds the image and the AppImage, and copies the AppImage to your
   Windows desktop.

The sections below are the manual equivalent.

## One-time: build the image

From the root of the qgroundcontrol checkout:

```bash
docker build --platform linux/amd64 -t e38-qgc-builder deploy/docker/e38
```

That takes 5–10 minutes the first time. Most of it is downloading Qt 5.15.2.
The `--platform linux/amd64` flag matters on Apple Silicon Macs, because Qt
5.15.2's Linux kit is x86_64 only. It runs through emulation there and is slow.

## Build the app

```bash
git submodule update --init --recursive   # once, if you haven't already
git fetch --unshallow 2>/dev/null || true # full history gives the right build number

docker run --rm --platform linux/amd64 \
    --user "$(id -u):$(id -g)" \
    -v "$PWD":/project/source \
    e38-qgc-builder
```

The result is `build-docker/package/E38MissionControl-x86_64.AppImage`. The raw
release folder is `build-docker/staging/`.

The compiler cache is kept in `build-docker/.ccache`, which makes rebuilds much
faster. AirMap support is turned off, because AirMap's SDK download no longer
exists.

### Options (pass with `-e NAME=value`)

| Variable        | Default        | What it does                                    |
|-----------------|----------------|-------------------------------------------------|
| `BUILD_TYPE`    | `StableBuild`  | `DailyBuild` for a dev/debug-flavoured build    |
| `JOBS`          | `nproc`        | parallel compile jobs (lower it if RAM is tight; ~1.5 GB/job) |
| `CLEAN`         | `0`            | `1` deletes `build-docker/` first               |
| `SKIP_APPIMAGE` | `0`            | `1` compiles only, no AppImage                  |
| `BUILD_DIR`     | `build-docker` | build folder name inside the source tree        |

For an interactive shell in the build environment:

```bash
docker run --rm -it --platform linux/amd64 -v "$PWD":/project/source e38-qgc-builder bash
```

## Windows (Docker Desktop)

This builds the **Linux** AppImage. It does not make a Windows `.exe`.

**Recommended: work from inside WSL.** Open an Ubuntu (WSL) terminal and clone
into the Linux filesystem, not under `/mnt/c/...`:

```bash
cd ~
git clone --recursive -b 4.2-Stable-E38 https://github.com/Event-38-Unmanned-Systems/qgroundcontrol.git
cd qgroundcontrol
```

From there, every command above works exactly as written. You can reach the
AppImage from Explorer at `\\wsl$\Ubuntu\home\<you>\qgroundcontrol\build-docker\package`.
This route avoids two problems:

- **Line endings:** Git for Windows converts files to CRLF by default. That breaks
  shell scripts (`bash\r: No such file or directory`) and the AppImage launcher.
- **Speed:** a bind mount from `C:\` into a Linux container is several times
  slower for a project this size than one from the WSL filesystem.

**If you must use a Windows checkout** (PowerShell):

```powershell
git clone --recursive --config core.autocrlf=false -b 4.2-Stable-E38 https://github.com/Event-38-Unmanned-Systems/qgroundcontrol.git
cd qgroundcontrol
docker build -t e38-qgc-builder deploy/docker/e38
docker run --rm -v "${PWD}:/project/source" e38-qgc-builder
```

Leave out `--user`, because `id` doesn't exist in PowerShell and isn't needed
there. On an existing checkout, `git config core.autocrlf false` alone isn't
enough. Re-clone, or run `git rm --cached -r . && git reset --hard`.

**Memory:** WSL2 gets half of your RAM by default, and each compile job uses up
to about 1.5 GB. If the build dies with `Killed` or `internal compiler error`,
pass `-e JOBS=4`, or raise the limit in `%UserProfile%\.wslconfig`
(`[wsl2]` then `memory=12GB`) and run `wsl --shutdown`.

## Notes

- The build folder has to be inside the source tree, because `custom/custom.pri`
  works out the build number with `git --git-dir ../.git`. `.gitignore` already
  ignores `build*/`.
- The AppImage bundles Qt, SDL2 and OpenSSL 1.1. Qt 5.15 needs OpenSSL 1.1, which
  Ubuntu 22.04 and newer don't ship.
- Like upstream QGC, the AppImage does **not** bundle GStreamer. Video needs
  GStreamer installed on the target machine:
  `sudo apt install gstreamer1.0-plugins-bad gstreamer1.0-libav gstreamer1.0-gl`.
  The user also has to be in the `dialout` group for serial telemetry radios.
- The base image is Ubuntu 20.04, so the AppImage runs on 20.04 and newer.
- Image build args: `QT_VERSION`, `QT_MODULES`, `AQT_VERSION`, `APPIMAGETOOL_URL`, `APPIMAGE_RUNTIME_URL`.
