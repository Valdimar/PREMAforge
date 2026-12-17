#!/bin/sh
# Builds libs/_premaforge.dll: PremaForgeModule.cpp plus the nui library, one static 32-bit DLL.
#
#   sh plugin/build.sh                        (from the PREMAforge folder, or from anywhere)
#   NUI_GXX=<g++> sh plugin/build.sh          pick the compiler
#
# Needs MinGW-w64 for 32-bit Windows (i686). On Windows, the easy way is MSYS2: open
# "MSYS2 MINGW32" and run   pacman -S mingw-w64-i686-gcc   once. On Linux / WSL:
#   sudo apt install g++-mingw-w64-i686
#
# The game locks a loaded DLL, so unload the addon (//lua unload PREMAforge) before building.
set -e
cd "$(dirname "$0")"
if [ -n "$NUI_GXX" ]; then GXX="$NUI_GXX"
elif command -v i686-w64-mingw32-g++ >/dev/null 2>&1; then GXX=i686-w64-mingw32-g++
else GXX=g++; fi                          # MSYS2's MINGW32 shell calls it plain g++
mkdir -p ../libs
"$GXX" -std=c++17 -O2 -m32 -shared -Wall -Wextra -Inui \
    PremaForgeModule.cpp nui/*.cpp exports.def \
    -o ../libs/_premaforge.dll -s -static -static-libgcc -static-libstdc++
echo "built libs/_premaforge.dll"
