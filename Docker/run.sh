#!/usr/bin/env bash
# Builds and tests the Velyra project in the current directory inside a reference platform container, with the same CI
# scripts GitHub runs. The image is (re)built first; that is quick once Docker has cached it.
#
# Usage: VelyraBuildUtils/Docker/run.sh <ubuntu|windows> [command...]
#   ubuntu   GCC on the Ubuntu release of the ubuntu-latest runner
#   windows  MSVC under Wine. Its first build downloads several GB from Microsoft and accepts the Visual Studio license
#            (see windows.Dockerfile)
#   command  Runs in the repo inside the container instead of ci/build-and-test.sh, for example "bash" for a shell
#
# Run it from the root of a repo. The repo is mounted at the same path as on the host, so paths in compiler errors are
# valid on the host too. Builds go to build-docker-<platform> (keep it out of git); set VL_BUILD_DIR and VL_BUILD_TYPE
# to change that (ci/settings.sh).
set -euo pipefail

docker_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
build_utils_dir="$(dirname "$docker_dir")"

platform="${1:-}"
if [[ "$platform" != "ubuntu" && "$platform" != "windows" ]]; then
    echo "Usage: $0 <ubuntu|windows> [command...]" >&2
    exit 1
fi
shift

if [[ "$build_utils_dir" != "$PWD"/* ]]; then
    echo "Run this from the root of the repo that contains VelyraBuildUtils" >&2
    exit 1
fi

build_args=(--build-arg "UID=$(id -u)" --build-arg "GID=$(id -g)")

image="velyra-build-$platform"
docker build --tag "$image" --file "$docker_dir/$platform.Dockerfile" "${build_args[@]}" "$build_utils_dir"

if [[ $# -eq 0 ]]; then
    set -- bash "$build_utils_dir/ci/build-and-test.sh"
fi

tty_args=()
if [[ -t 0 && -t 1 ]]; then
    tty_args=(--interactive --tty)
fi

docker run --rm "${tty_args[@]}" \
    --volume "$PWD:$PWD" --workdir "$PWD" \
    --env VL_BUILD_DIR="${VL_BUILD_DIR:-build-docker-$platform}" \
    --env VL_BUILD_TYPE="${VL_BUILD_TYPE:-Debug}" \
    "$image" "$@"
