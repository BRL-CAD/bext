#!/bin/sh
set -eu

repository_root=$(CDPATH= cd "$(dirname "$0")" && pwd)
manifest="$repository_root/bootstrap/CMakeSource.txt"
cmake_version=$(awk '$1 == "version" { print $2 }' "$manifest")
cmake_tag=$(awk '$1 == "tag" { print $2 }' "$manifest")
cmake_revision=$(awk '$1 == "revision" { print $2 }' "$manifest")
cmake_repository=$(awk '$1 == "repository" { print $2 }' "$manifest")
if [ -z "$cmake_version" ] || [ -z "$cmake_tag" ] ||
    [ -z "$cmake_revision" ] || [ -z "$cmake_repository" ]; then
    echo "Invalid CMake source manifest: $manifest" >&2
    exit 1
fi

system_name=$(uname -s)
case "$system_name" in
    MINGW*|MSYS*) executable_name=cmake.exe ;;
    Linux|Darwin) executable_name=cmake ;;
    *) echo "Unsupported bootstrap platform: $system_name" >&2; exit 1 ;;
esac
platform=$(printf '%s' "$system_name-$(uname -m)" | tr '[:upper:]/' '[:lower:]-')
tools_root="$repository_root/out/bootstrap-tools"
source_root="$tools_root/cmake-$cmake_version-source"
build_root="$tools_root/cmake-$cmake_version-$platform-build"
install_root="$tools_root/cmake-$cmake_version-$platform"
cmake_executable="$install_root/bin/$executable_name"
ctest_executable="$install_root/bin/ctest${executable_name#cmake}"
cpack_executable="$install_root/bin/cpack${executable_name#cmake}"
runtime_data="$install_root/share/cmake-${cmake_version%.*}"
stamp="$install_root/.bootstrap-revision"

remove_bootstrap_tree()
{
    candidate=$1
    case "$candidate" in
        "$tools_root"/*) rm -rf "$candidate" ;;
        *) echo "Refusing to remove path outside bootstrap tools: $candidate" >&2; exit 1 ;;
    esac
}

if [ ! -x "$cmake_executable" ] || [ ! -x "$ctest_executable" ] || [ ! -x "$cpack_executable" ] ||
    [ ! -f "$runtime_data/Modules/CMake.cmake" ] || [ ! -d "$runtime_data/Templates" ] ||
    [ ! -f "$stamp" ] || [ "$(cat "$stamp")" != "$cmake_revision" ]; then
    mkdir -p "$tools_root"
    source_ready=false
    if [ -f "$source_root/Source/CMakeVersion.cmake" ] &&
        [ "$(git -C "$source_root" rev-parse HEAD 2>/dev/null || true)" = "$cmake_revision" ]; then
        source_ready=true
    fi
    if [ "$source_ready" = false ]; then
        if [ "${BEXT_BOOTSTRAP_OFFLINE:-OFF}" = ON ]; then
            echo "Offline bootstrap requires CMake $cmake_revision at $source_root" >&2
            exit 1
        fi
        if ! command -v git >/dev/null 2>&1; then
            echo "CMake bootstrap requires Git" >&2
            exit 1
        fi
        clone_root=$(mktemp -d "$tools_root/clone.XXXXXX")
        trap 'remove_bootstrap_tree "$clone_root"' EXIT HUP INT TERM
        git clone --branch "$cmake_tag" --depth 1 --single-branch \
            "$cmake_repository" "$clone_root"
        actual_revision=$(git -C "$clone_root" rev-parse HEAD)
        if [ "$actual_revision" != "$cmake_revision" ]; then
            echo "CMake tag $cmake_tag resolved to $actual_revision instead of $cmake_revision" >&2
            exit 1
        fi
        remove_bootstrap_tree "$source_root"
        mv "$clone_root" "$source_root"
        trap - EXIT HUP INT TERM
    fi

    jobs=${BEXT_BOOTSTRAP_JOBS:-}
    if [ -z "$jobs" ]; then
        jobs=$(getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 1)
    fi
    make_program=${MAKE:-}
    if [ -z "$make_program" ]; then
        if command -v gmake >/dev/null 2>&1; then
            make_program=gmake
        else
            make_program=make
        fi
    fi
    mkdir -p "$build_root" "$install_root/bin" "$runtime_data"
    rm -f "$stamp"
    (
        cd "$build_root"
        # Upstream probes test-only languages even with its test suite disabled.
        "$source_root/bootstrap" --parallel="$jobs" --prefix="$install_root" -- \
            -DBUILD_CursesDialog=OFF -DBUILD_QtDialog=OFF -DBUILD_TESTING=OFF \
            -DCMAKE_Fortran_COMPILER:FILEPATH=NOTFOUND -DCMAKE_Swift_COMPILER:FILEPATH=NOTFOUND
        "$make_program" -j "$jobs" cmake ctest cpack
    )
    cp "$build_root/bin/$executable_name" "$cmake_executable"
    cp "$build_root/bin/ctest${executable_name#cmake}" "$ctest_executable"
    cp "$build_root/bin/cpack${executable_name#cmake}" "$cpack_executable"
    cp -R "$source_root/Modules/." "$runtime_data/Modules"
    cp -R "$source_root/Templates/." "$runtime_data/Templates"
    # Publish completion only after the full runtime has been staged.
    "$cmake_executable" --version >/dev/null
    printf '%s\n' "$cmake_revision" > "$stamp"
fi

exec "$cmake_executable" "$@"
