#!/usr/bin/env bash
# Builds the app in the current directory in Release and installs it. The app describes what to install with
# vl_package_app, see cmake/Packaging.cmake.
#
# By default it builds the .deb and installs that with apt, so apt can upgrade and remove it like any other package
# (sudo apt remove <name>). With --user, or on a system without apt, it installs in ~/.local instead, without root.
#
# Usage: VelyraBuildUtils/ci/install.sh [--user] [extra cmake arguments...]
#   VL_BUILD_DIR  Defaults to build-install, so it does not touch the build folders of your IDE or of the CI scripts
set -euo pipefail
ci_dir="$(dirname "${BASH_SOURCE[0]}")"

user_install=false
if [[ "${1:-}" == "--user" ]]; then
    user_install=true
    shift
fi
if ! command -v apt-get > /dev/null || ! command -v dpkg-deb > /dev/null; then
    echo "No apt on this system, installing in ~/.local"
    user_install=true
fi

export VL_BUILD_DIR="${VL_BUILD_DIR:-build-install}"
export VL_BUILD_TYPE=Release
source "$ci_dir/settings.sh"

generator=()
if command -v ninja > /dev/null; then
    generator=(-G Ninja)
fi
# VL_USE_SYSTEM_LIBS=OFF: libraries are fetched and linked statically, so the package does not depend on a library that
# was installed by hand (such as spdlog in /usr/local) and also works on other machines
cmake -S . -B "$build_dir" "${generator[@]}" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF -DVL_USE_SYSTEM_LIBS=OFF "$@"
cmake --build "$build_dir" --parallel

if [[ ! -f "$build_dir/vl-package/component" ]]; then
    echo "Nothing to install: call vl_package_app in CMakeLists.txt, see VelyraBuildUtils/cmake/Packaging.cmake" >&2
    exit 1
fi
component="$(< "$build_dir/vl-package/component")"

if $user_install; then
    cmake --install "$build_dir" --component "$component" --prefix "$HOME/.local"
    echo
    echo "Installed in ~/.local, make sure ~/.local/bin is on your PATH."
    echo "Uninstall with: xargs rm -v < $build_dir/install_manifest_$component.txt"
else
    bash "$ci_dir/package.sh" "$build_dir/package" > /dev/null
    package=("$(realpath "$build_dir/package")"/*.deb)
    echo "Installing ${package[0]}"
    # --reinstall: uncommitted changes do not change the version
    sudo apt-get install -y --reinstall "${package[0]}"
    echo
    echo "Installed $component, uninstall with: sudo apt remove $component"
fi
