@echo off
rem Builds ..\libs\_premaforge.dll with MinGW-w64 (32-bit). Needs MSYS2 with the 32-bit compiler:
rem   install MSYS2 (msys2.org), open "MSYS2 MINGW32" and run:  pacman -S mingw-w64-i686-gcc
rem Unload the addon first (//lua unload PREMAforge): the game locks a loaded DLL.
setlocal enabledelayedexpansion
cd /d "%~dp0"
set "GXX=i686-w64-mingw32-g++"
if exist "C:\msys64\mingw32\bin\g++.exe" (
    set "PATH=C:\msys64\mingw32\bin;%PATH%"
    set "GXX=C:\msys64\mingw32\bin\g++.exe"
)
set "SRC="
for %%f in (nui\*.cpp) do set "SRC=!SRC! %%f"
if not exist ..\libs mkdir ..\libs
"%GXX%" -std=c++17 -O2 -m32 -shared -Wall -Wextra -Inui PremaForgeModule.cpp %SRC% exports.def -o ..\libs\_premaforge.dll -s -static -static-libgcc -static-libstdc++
if errorlevel 1 (
    echo Build failed. Is MSYS2's 32-bit g++ installed? See the comments at the top of this file.
    exit /b 1
)
echo built libs\_premaforge.dll
