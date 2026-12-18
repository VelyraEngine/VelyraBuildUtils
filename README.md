# VelyraBuildUtils
Build utilities for other Velyra repos. This lib is included as a submodule in every Velyra Repo.

## CMake Modules

The following CMake utilities are available:

### Configuration.cmake
Project configuration utilities and helpers.

### PrettyColors.cmake
Colored output for CMake messages.

### CompilerFlags.cmake
Compiler flag management for different build configurations.

### FetchLibs.cmake
Utilities for fetching and managing external dependencies.

### CodeCoverage.cmake
Comprehensive code coverage analysis for C++ projects.
- Line, branch, and function coverage metrics
- Multiple report formats (HTML, XML, JSON, terminal)
- Automatic exclusion of third-party code
- GCC and Clang support

See [cmake/CodeCoverage.md](cmake/CodeCoverage.md) for detailed usage instructions.

### Packaging.cmake
`vl_package_app` makes an app installable: it installs its executables and describes its Debian package,
`<name>_<version>_<arch>.deb`. See the comment above the function for all arguments. Libraries do not call it. Only the
top-level project is packaged, and only the files of the app: the install rules of fetched libraries stay out.

```cmake
project(FinanceManager VERSION 1.0.0 DESCRIPTION "Manage your finances")
...
vl_package_app(TARGETS FinanceManagerApp GUI ICON resources/icon.svg CATEGORIES Office Finance)
```

`GUI` adds a launcher entry (`/usr/share/applications/<name>.desktop`) and the runtime libraries GLFW and OpenGL load
themselves, which `dpkg-shlibdeps` cannot see. The version gets the time and hash of the last commit appended, so apt
sees every newer commit as an upgrade.

## Installing apps

Every app gets the same `install.sh` in its root, so it can be installed on a machine without knowing anything about it:

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
git submodule update --init --recursive
exec VelyraBuildUtils/ci/install.sh "$@"
```

- `./install.sh`: builds in Release, makes the `.deb` and installs it with apt. Upgrade by running it again, uninstall
  with `sudo apt remove <name>`. Needs sudo.
- `./install.sh --user`: installs in `~/.local` without root, also used on systems without apt.
- Or skip building: download the `.deb` from the GitHub release of the app and `sudo apt install ./<name>_*.deb`.

User data of the apps lives in `~/.config`, so installing, upgrading or removing never touches it.

`install.sh` and the app workflow configure with `-DVL_USE_SYSTEM_LIBS=OFF`: `vl_find_or_fetch` then skips the libraries
installed on the machine and fetches them, so they are linked statically. A package built on a machine with a shared
library installed by hand, such as spdlog in `/usr/local`, then still works everywhere. Development builds keep
`VL_USE_SYSTEM_LIBS=ON` and use the installed libraries for a faster configure. `ci/package.sh` warns when a package
depends on a library that no Debian package provides.

### Windows

Packaging for Windows is not done yet. On Windows `vl_package_app` only makes a portable ZIP
(`cpack --config <build dir>/CPackConfig.cmake`), untested; `install.sh`, `package.sh` and the app workflow are Linux
only. What a real Windows package still needs:

- **Format**: the ZIP plus an `.exe` installer made with NSIS (CPack generator `NSIS`): a Start menu shortcut and an
  uninstall entry in Settings > Apps. An `.msi` (WiX) is possible but needs a fixed upgrade GUID per app and a purely
  numeric version (at most 255.255.65535), so not the `x.y.z+<time>.<hash>` version of the `.deb`.
- **No console window**: a `GUI` app must be a Windows GUI program (`WIN32_EXECUTABLE`, and `/ENTRY:mainCRTStartup` with
  MSVC so `main()` keeps working), or a console opens next to it. Logs then only go to a file sink.
- **MSVC runtime**: link it statically (`CMAKE_MSVC_RUNTIME_LIBRARY`, set before the libraries are fetched), so the
  `.exe` does not need `vcruntime140.dll` on the target PC.
- **Icon**: an `.ico` for the `.exe` and the installer.
- **Workflow**: a Windows job in `.github/workflows/app.yml`, off by default and turned on per app once it runs there.
- **Unsigned**: SmartScreen warns the first time the installer runs (More info > Run anyway), signing needs a paid
  certificate.
- **VelyraAppFramework**: `GitSync` starts git with `std::system`, which in a Windows GUI program flashes a console
  window for every git command; it needs `CreateProcess` with `CREATE_NO_WINDOW` there.

## CI scripts

The `ci` folder holds the CI of every Velyra repo. CI changes reach a repo when its VelyraBuildUtils submodule is
updated, just like the CMake modules.

- `ci/install-deps-linux.sh`: installs the compilers and the system libraries GLFW, OpenGL and the native file dialog
  need on Ubuntu (the `ubuntu-latest` runner). Each package is commented with the reason it is needed.
- `ci/configure.sh`, `ci/build.sh` and `ci/test.sh`: configure with the tests enabled (Ninja on Linux, MSVC on
  Windows), build, and run the tests. Without a display, tests run on a virtual X display (xvfb). Run them from the root of a repo. They build in
  `build-ci` as `Debug` by default; set `VL_BUILD_DIR` and `VL_BUILD_TYPE` to change that (`ci/settings.sh`).
- `ci/build-and-test.sh [build dir] [build type] [cmake args...]`: runs the three scripts above in one go, for local use.
- `ci/workflow-ubuntu.yml` and `ci/workflow-windows.yml`: the GitHub workflows every repo uses as
  `.github/workflows/ubuntu.yml` and `.github/workflows/windows.yml`. They only call the scripts above. There is one
  workflow per platform because a GitHub status badge shows the status of a whole workflow, not of a single job:

  ```markdown
  ![Ubuntu Build](https://github.com/VelyraEngine/<Repo>/actions/workflows/ubuntu.yml/badge.svg?branch=main)
  ![Windows Build](https://github.com/VelyraEngine/<Repo>/actions/workflows/windows.yml/badge.svg?branch=main)
  ```
- `ci/package.sh [output folder]`: builds the `.deb` of a project that calls `vl_package_app`, from the build of
  `ci/build.sh`, into `build-package` by default. Package a Release build: `VL_BUILD_TYPE=Release`.
- `ci/install.sh [--user]`: builds an app in Release and installs it, see [Installing apps](#installing-apps).
- `ci/workflow-app.yml`: the workflow of an app, used as `.github/workflows/ubuntu.yml`. Unlike the other templates it
  holds no steps: it calls the reusable workflow `.github/workflows/app.yml` of this repo, which builds, tests and
  packages the app (amd64, optionally arm64) and uploads the `.deb` as an artifact of the run. Pushing a tag `v*`
  also publishes the `.deb` as a GitHub release, where it stays (artifacts expire after 90 days). The steps run the
  scripts of the app's own submodule, so the submodule must have `ci/package.sh`. Libraries keep the templates below.
- `ci/workflow-ubuntu-arm.yml`: the Ubuntu workflow on a native ARM64 runner (`ubuntu-24.04-arm`), used as
  `.github/workflows/ubuntu-arm.yml` by the repos that must build for ARM64 (the Raspberry Pi of Redline):

  ```markdown
  ![Ubuntu ARM Build](https://github.com/VelyraEngine/<Repo>/actions/workflows/ubuntu-arm.yml/badge.svg?branch=main)
  ```

## Docker reference platforms

The `Docker` folder holds the reference platforms: container images that build and test a repo with the same CI
scripts GitHub runs, so a CI failure can be reproduced locally, including the Windows one from a Linux machine.

- `Docker/ubuntu.Dockerfile`: GCC on the Ubuntu release of the `ubuntu-latest` runner, with the packages of
  `ci/install-deps-linux.sh`.
- `Docker/windows.Dockerfile`: the MSVC compiler and the Windows SDK from [msvc-wine](https://github.com/mstorsjo/msvc-wine),
  running under Wine, so MSVC-only warnings and errors show up as on the `windows-latest` runner. Tests run under Wine
  too.
  Building it downloads several GB from Microsoft and accepts the
  [Visual Studio license](https://go.microsoft.com/fwlink/?LinkId=2086102).
  It builds with Ninja instead of the Visual Studio generator, so it checks the code, not the MSBuild project.
- `Docker/run.sh <ubuntu|windows> [command...]`: builds the image (quick once cached) and runs `ci/build-and-test.sh`
  in it, or the given command, such as `bash` for a shell. Run it from the root of a repo:

  ```bash
  VelyraBuildUtils/Docker/run.sh ubuntu
  VelyraBuildUtils/Docker/run.sh windows
  ```

  The repo is mounted at the same path as on the host and the container runs with your user ID, so paths in errors
  are valid on the host and build files are yours. Builds go to `build-docker-<platform>`; add `build-docker-*/` to
  the repo's `.gitignore`. `VL_BUILD_DIR` and `VL_BUILD_TYPE` work as for the CI scripts.

## Usage

Include in your project's `CMakeLists.txt`:

```cmake
include(VelyraBuildUtils/VelyraBuildUtils.cmake)
```

This automatically includes all utility modules.
