#!/bin/bash
# Configures and builds the game (Metal only, so no Vulkan SDK is needed) into build/macos-vulkan.
# Needs: brew install cmake ninja meson ccache glslang ffmpeg openssl@3 protobuf pkg-config, and VCPKG_ROOT.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${VCPKG_ROOT:?set VCPKG_ROOT to a vcpkg checkout}"
export VCPKG_ROOT VCPKG_DEFAULT_TRIPLET=arm64-osx VCPKG_DISABLE_METRICS=1 OPENSSL_ROOT_DIR=/opt/homebrew/opt/openssl@3 CC=clang CXX=clang++
export PKG_CONFIG_PATH=$OPENSSL_ROOT_DIR/lib/pkgconfig:/opt/homebrew/lib/pkgconfig
cmake --preset macos-vulkan -DSAGE_USE_MOLTENVK=OFF -DSAGE_GFX_DXVK=OFF -DRTS_BUILD_GENERALS=OFF -DRTS_BUILD_CORE_TOOLS=OFF -DSAGE_UPDATE_CHECK=OFF
cmake --build build/macos-vulkan --target z_generals
