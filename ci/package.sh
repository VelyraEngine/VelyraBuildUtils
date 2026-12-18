#!/usr/bin/env bash
# Builds the .deb of the project built by build.sh. The project describes its package with vl_package_app, see
# cmake/Packaging.cmake. Build in Release for a package: VL_BUILD_TYPE=Release.
# Usage: VelyraBuildUtils/ci/package.sh [output folder]   Defaults to build-package
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/settings.sh"

output_dir="${1:-build-package}"

if [[ ! -f "$build_dir/CPackConfig.cmake" ]]; then
    echo "No $build_dir/CPackConfig.cmake: configure and build first, and call vl_package_app in CMakeLists.txt" >&2
    exit 1
fi

# dpkg-shlibdeps (dpkg-dev) finds the packages of the libraries the executables link, CPack needs file for it too
missing=()
command -v dpkg-shlibdeps > /dev/null || missing+=(dpkg-dev)
command -v file > /dev/null || missing+=(file)
if (( ${#missing[@]} )); then
    sudo=""
    if [[ "$(id -u)" -ne 0 ]]; then
        sudo="sudo"
    fi
    DEBIAN_FRONTEND=noninteractive $sudo apt-get install -y --no-install-recommends "${missing[@]}"
fi

rm -rf "$output_dir"
cpack --config "$build_dir/CPackConfig.cmake" -B "$output_dir"
rm -rf "$output_dir/_CPack_Packages"
dpkg-deb --info "$output_dir"/*.deb
dpkg-deb --contents "$output_dir"/*.deb

# Libraries that no package provides, such as one installed by hand in /usr/local, are left out of the dependencies.
# The package then only works on machines that happen to have them too.
contents="$(mktemp -d)"
trap 'rm -rf "$contents"' EXIT
dpkg-deb --extract "$output_dir"/*.deb "$contents"
while IFS= read -r -d '' executable; do
    if ! file --brief "$executable" | grep -q '^ELF'; then
        continue
    fi
    while IFS= read -r library; do
        message="$(basename "$executable") needs $library, which is not from a package: the .deb only works on machines that have it too. Build in CI or in VelyraBuildUtils/Docker/run.sh ubuntu for a package that works everywhere"
        if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
            echo "::warning::$message"
        else
            echo "WARNING: $message" >&2
        fi
    done < <(ldd "$executable" | awk '/not found|=> \/(usr\/local|opt|home)\// { print $1 " (" ($3 == "not" ? "not found" : $3) ")" }')
done < <(find "$contents" -type f -perm -u+x -print0)
