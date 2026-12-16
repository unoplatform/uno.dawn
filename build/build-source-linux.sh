#!/usr/bin/env bash
# Builds Dawn's static library from source for Linux x64 or arm64, with clang against an Ubuntu 22.04 sysroot (see
# make-sysroot.sh). Same configuration as Dawn's release build (.github/workflows/dawn-ci.cmake), without samples, tests
# or tools, and built for size with ThinLTO (see README.md): link it with link-linux.sh, which links with lld.
# Usage: build-source-linux.sh <dir to clone into> <x64|arm64> <sysroot> <out dir> [dir holding ld.lld]
# Writes <out>/libwebgpu_dawn.a. Then: link-linux.sh <out>/libwebgpu_dawn.a ... with the same target and sysroot.
set -euo pipefail
src=$1; arch=$2; sysroot=$(cd "$3" && pwd); out=$4; lld_dir=${5:-}
case "$arch" in
	x64) processor=x86_64 ;;
	arm64) processor=aarch64 ;;
	*) echo "Unknown architecture: $arch" >&2; exit 1 ;;
esac
here=$(cd "$(dirname "$0")" && pwd)
commit=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['commit'])" "$here/../dawn.json")
if [ ! -d "$src/.git" ]; then
	git init -q "$src"
	git -C "$src" remote add origin https://dawn.googlesource.com/dawn
fi
if [ "$(git -C "$src" rev-parse HEAD 2>/dev/null)" != "$commit" ]; then
	git -C "$src" fetch -q --depth 1 origin "$commit"
	git -C "$src" checkout -q --force FETCH_HEAD
fi
python3 "$here/patch.py" "$src"

build="$src/out/linux-$arch"
size_flags="-Os -ffunction-sections -fdata-sections -flto=thin -DNDEBUG"
mkdir -p "$build"
linker="-fuse-ld=lld"
[ -n "$lld_dir" ] && linker="$linker --ld-path=$lld_dir/ld.lld"
cat > "$build/toolchain.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR $processor)
set(CMAKE_SYSROOT "$sysroot")
set(CMAKE_C_COMPILER clang)
set(CMAKE_CXX_COMPILER clang++)
set(CMAKE_C_COMPILER_TARGET $processor-linux-gnu)
set(CMAKE_CXX_COMPILER_TARGET $processor-linux-gnu)
set(CMAKE_EXE_LINKER_FLAGS_INIT "$linker")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "$linker")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
set(ENV{PKG_CONFIG_SYSROOT_DIR} "$sysroot")
set(ENV{PKG_CONFIG_LIBDIR} "$sysroot/usr/lib/$processor-linux-gnu/pkgconfig:$sysroot/usr/share/pkgconfig")
EOF
cmake -S "$src" -B "$build" -G Ninja \
	-C "$src/.github/workflows/dawn-ci.cmake" \
	-DCMAKE_TOOLCHAIN_FILE="$build/toolchain.cmake" \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_C_COMPILER_LAUNCHER= -DCMAKE_CXX_COMPILER_LAUNCHER= \
	-DDAWN_BUILD_MONOLITHIC_LIBRARY=STATIC \
	-DDAWN_BUILD_SAMPLES=OFF -DDAWN_BUILD_TESTS=OFF -DDAWN_USE_GLFW=OFF -DDAWN_USE_WAYLAND=OFF \
	-DTINT_BUILD_TESTS=OFF -DTINT_BUILD_CMD_TOOLS=OFF -DTINT_BUILD_IR_BINARY=OFF -DDAWN_BUILD_PROTOBUF=OFF \
	-DDAWN_ENABLE_SPIRV_VALIDATION=OFF -DTINT_BUILD_SPV_READER=OFF \
	-DCMAKE_C_FLAGS_RELEASE="$size_flags" -DCMAKE_CXX_FLAGS_RELEASE="$size_flags"
cmake --build "$build" --target webgpu_dawn
mkdir -p "$out"
cp "$(find "$build" -name libwebgpu_dawn.a | head -1)" "$out/"
echo "Built $out/libwebgpu_dawn.a"
