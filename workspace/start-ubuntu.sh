#!/bin/bash
set -euo pipefail
IFS=$'\n\t'

icefolder=ice_v1_3
maxplayers=24
hiDef=1
skipDistro=0
debug=0
singlePlayer=0
detailTextures=0
mapName=snowyard
listen=0
while getopts "m:h:s:d:l:p:t:w:" flag
do
    case "${flag}" in
        m) maxplayers=${OPTARG};;
        h) hiDef=${OPTARG};;
        s) skipDistro=${OPTARG};;
        d) debug=${OPTARG};;
        l) listen=${OPTARG};;
        p) singlePlayer=${OPTARG};;
        t) detailTextures=${OPTARG};;
        w) mapName=${OPTARG};;
    esac
done
echo "maxplayers is $maxplayers...";
echo "hi-def models is $hiDef...";
echo "skip distro is $skipDistro...";
echo "map is $mapName...";

function doCopy() {
    if [[ ! -f libs/dlls/gravebot.so ]]; then
        echo 'Missing libs/dlls/gravebot.so; run ./build-linux.sh first.'
        exit 1
    fi

    echo 'Validating libs/dlls/gravebot.so before copy...'
    ldd_out="$(ldd -r libs/dlls/gravebot.so 2>&1)" || { echo "$ldd_out"; echo 'ldd failed; refusing to install.'; exit 1; }
    if echo "$ldd_out" | grep -Eq "undefined symbol|not found"; then
        echo "$ldd_out"
        echo 'gravebot.so has unresolved symbols or missing dependencies; refusing to install.'
        exit 1
    fi

    echo 'Copying so libs to redist...'
    sudo cp libs/dlls/ice.so redist/dlls/
    sudo cp libs/dlls/gravebot.so redist/dlls/
    sudo cp libs/cl_dlls/client.so redist/cl_dlls/
    sudo cp libs/dlls/ice.so redist_sp/dlls/
    sudo cp libs/dlls/gravebot.so redist_sp/dlls/

    installFolder=~/.steam/debian-installation/steamapps/common/Half-Life

    rm -rf  ${installFolder}/${icefolder}/
    rm -rf  ${installFolder}/${icefolder}_hd/
    rm -rf  ${installFolder}/${icefolder}_sp/
    cp -a redist/. ${installFolder}/${icefolder}/
    cp -a redist_hd/. ${installFolder}/${icefolder}_hd/
    cp -a redist_sp/. ${installFolder}/${icefolder}_sp/
    # Language overlays (powershell/Languages.psm1): redist_<code> -> <icefolder>_<language>
    for overlay in ru:russian de:german es:spanish; do
        rm -rf  ${installFolder}/${icefolder}_${overlay#*:}/
        cp -a redist_${overlay%%:*}/. ${installFolder}/${icefolder}_${overlay#*:}/
    done

    echo 'gravebot.so hashes (source and installed):'
    sha256sum libs/dlls/gravebot.so
    sha256sum "${installFolder}/${icefolder}/dlls/gravebot.so"

    if [[ $detailTextures -eq 1 ]]; then
        echo 'Including detailed textures...'
        cp -a detailed-textures/maps/. ${installFolder}/${icefolder}/maps/
        mkdir -p ${installFolder}/${icefolder}/gfx/detail
        cp -a detailed-textures/gfx/detail/. ${installFolder}/${icefolder}/gfx/detail/
        cp -a detailed-textures/detailed_textures_readme.txt ${installFolder}/${icefolder}
        echo 'Done including detailed textures.'
    fi
}

if [[ $skipDistro -eq 0 ]]; then
    doCopy
fi

if [[ $singlePlayer -eq 1 ]]; then
    echo "single player is enabled";
    icefolder+="_sp"
fi

function is32BitElf() {
    # Byte 4 of the ELF header (EI_CLASS) is 01 for 32-bit objects.
    [[ "$(od -An -tx1 -j4 -N1 "$1" 2>/dev/null | tr -d ' \n')" == 01 ]]
}

function findSteamLib() {
    # Prints the folder of a 32-bit copy of library $1 inside the Steam install, preferring the scout runtime.
    local steamRoot path
    steamRoot="$(readlink -f ~/.steam/steam 2>/dev/null || readlink -f ~/.local/share/Steam 2>/dev/null || true)"
    [[ -n "$steamRoot" && -d "$steamRoot" ]] || return 1
    while IFS= read -r path; do
        if is32BitElf "$(readlink -f "$path")"; then
            dirname "$path"
            return 0
        fi
    done < <(find "$steamRoot" -name "$1" -not -path '*/var/tmp-*' 2>/dev/null \
             | awk '{ p = 3; if ($0 ~ /steam-runtime\/.*i386/) p = 1; else if ($0 ~ /steamrt32|ubuntu12_32/) p = 2; print p "\t" $0 }' \
             | sort -n | cut -f2-)
    return 1
}

function buildDebugLibraryPath() {
    local gameDir=$1
    local libPath="$gameDir" dir real seen=":" runtime lib found
    local -a candidates=()
    # Host 32-bit libraries first, so the runtime only fills gaps (vorbis, SDL2, ...). Older runtime copies
    # (libstdc++, libdrm, ...) ahead of the host ones stop the host Mesa DRI drivers from loading.
    for dir in /lib/i386-linux-gnu /usr/lib/i386-linux-gnu /lib32 /usr/lib32; do
        candidates+=("$dir")
    done
    # Scout runtime (what hl_linux is built against). Older Steam clients unpack it to ubuntu12_32/steam-runtime,
    # current ones keep it under SteamLinuxRuntime; var/steam-runtime is the copy that setup.sh has pinned.
    for runtime in ~/.steam/steam/steamapps/common/SteamLinuxRuntime/var/steam-runtime \
                   ~/.steam/steam/steamapps/common/SteamLinuxRuntime/steam-runtime \
                   ~/.steam/bin32/steam-runtime \
                   ~/.steam/steam/ubuntu12_32/steam-runtime; do
        candidates+=("$runtime/pinned_libs_32" "$runtime/usr/lib/i386-linux-gnu" "$runtime/lib/i386-linux-gnu")
    done
    # Current Steam client: flat 32-bit library folders (~/.steam/bin32 -> steamrt32)
    candidates+=(~/.steam/bin32 ~/.steam/steam/steamrt32 ~/.steam/steam/ubuntu12_32)

    for dir in "${candidates[@]}"; do
        [[ -d "$dir" ]] || continue
        real="$(readlink -f "$dir")"
        [[ "$seen" == *":$real:"* ]] && continue
        seen+="$real:"
        libPath+=":$real"
    done

    # Resolve anything hw.so still cannot find (Steam keeps moving its runtime libraries).
    # Repeat because a library found here can have missing dependencies of its own.
    local -a missing=()
    local pass tried=":" added
    for pass in 1 2 3 4 5; do
        missing=()
        while IFS= read -r lib; do
            [[ -n "$lib" ]] && missing+=("$lib")
        done < <(LD_LIBRARY_PATH="$libPath" ldd "$gameDir/hw.so" 2>/dev/null | awk '/not found/ { print $1 }' || true)
        added=0
        for lib in ${missing[@]+"${missing[@]}"}; do
            [[ "$tried" == *":$lib:"* ]] && continue
            tried+="$lib:"
            if found="$(findSteamLib "$lib")"; then
                echo "Found $lib in $found" >&2
                libPath+=":$found"
                added=1
            else
                echo "Warning: no 32-bit $lib found; hw.so will fail to load. Install the Ubuntu :i386 package that provides it." >&2
            fi
        done
        [[ $added -eq 1 ]] || break
    done

    if ! compgen -G '/usr/lib/i386-linux-gnu/dri/*_dri.so' >/dev/null; then
        echo 'Warning: no 32-bit Mesa DRI drivers found; OpenGL will fail to start.' >&2
        echo '         Install them with: sudo apt install libgl1-mesa-dri:i386 libgl1:i386' >&2
    fi

    echo "$libPath"
}

if [[ $debug -eq 1 ]]; then
    export LC_ALL="en_US.UTF-8"
    workspaceDir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    gameDir=~/.steam/debian-installation/steamapps/common/Half-Life
    gameLibPath="$(buildDebugLibraryPath "$gameDir")"
    echo "Game LD_LIBRARY_PATH is $gameLibPath"
    ulimit -c unlimited
    cd "$gameDir"
    # Set the library path for the debugged game only, so the 64-bit gdb does not load 32-bit runtime libraries.
    gdbArgs=(-ex "set environment LD_LIBRARY_PATH=$gameLibPath" -ex "directory $workspaceDir/grave-bot-src/dlls" -ex "directory $workspaceDir/src/dlls" -ex "directory $workspaceDir/src/cl_dll" -ex=r)
    if [[ $listen -eq 0 ]]; then
        gdb "${gdbArgs[@]}" --args hl_linux -console -dev -condebug -game ${icefolder} -zone 8192 -heapsize 131047 -windowed -gl -w 640 -h 480 +fs_perf_warnings 1 +fs_precache_timings 1 +fs_startup_timings 1 +developer 2 +log on +sv_lan 1 +mp_gamemode gungame +deathmatch 1 +map ${mapName} +maxplayers ${maxplayers} +_sethdmodels ${hiDef} +sv_cheats 1
    else
        gdb "${gdbArgs[@]}" --args hlds_linux -autoupdate -secure -console -dev -condebug -game ${icefolder} -zone 8192 -heapsize 131047 -windowed -gl -w 640 -h 480 -norestart +fs_perf_warnings 1 +fs_precache_timings 1 +fs_startup_timings 1 +developer 2 +log on +sv_lan 1 +mp_gamemode gungame +deathmatch 1 +map ${mapName} +maxplayers ${maxplayers} +_sethdmodels ${hiDef} +sv_cheats 1
    fi
else
    if [[ $listen -eq 1 ]]; then
        steam steam://rungameid/70//-console%20-dev%20-condebug%20-game%20${icefolder}%20-zone%208192%20-windowed%20-gl%20-w%20640%20-h%20480%20+developer%202%20+log%20on%20+sv_lan%201%20+map%20${mapName}%20+deathmatch%201%20+maxplayers%20${maxplayers}%20+_sethdmodels%20${hiDef}
    else
        steam steam://rungameid/90//-console%20-dev%20-condebug%20-game%20${icefolder}%20-zone%208192%20-windowed%20-gl%20-w%20640%20-h%20480%20-norestart%20+developer%202%20+log%20on%20+sv_lan%201%20+map%20${mapName}%20+deathmatch%201%20+maxplayers%20${maxplayers}%20+_sethdmodels%20${hiDef}
    fi
fi
