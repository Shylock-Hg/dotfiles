#!/usr/bin/env bash
# Install 80对战平台 (80 Battle Platform) into a dedicated Wine prefix.
#
# The official NSIS installer fails its embedded CRC check even though the file
# is validly signed and its payload extracts cleanly. Run it with /NCRC, which
# skips only that check. The installer is interactive; silent mode (/NCRC /S)
# exits without installing anything.
set -euo pipefail

readonly INSTALLER_URL='https://80dzoss.80dzgame.com/installers/80duizhan_1.9.9.61_guanwang.exe'
readonly INSTALLER_SHA256='46109705805db28cba2d9bbfaeeb7cd1972e580ffb5f9e2ab19f722987b4c1b6'
readonly APP_DIR_REL='Program Files (x86)/80duizhan'
DOWNLOAD_DIR="${WINE_80DZ_DOWNLOAD_DIR:-$HOME/Downloads/80dz}"
reinstall=false

usage() {
    cat <<'USAGE'
Usage: wine/80dz-setup.sh [--reinstall]

Set up the Wine prefix, install CJK fonts and the 80对战平台 client, and add the
Linux launcher and desktop entry. Run as your desktop user, without sudo.

  --reinstall   Download and run the installer again over an existing install
  -h, --help    Show this help

Environment:
  WINE_80DZ_PREFIX        Wine prefix (default: saved prefix or ~/.wine-80dz)
  WINE_80DZ_DOWNLOAD_DIR  Installer directory (default: ~/Downloads/80dz)

The installer needs a display. In its window, keep the user agreement checked,
click 立即安装, then 立即体验. Login uses WeChat/QQ and is not automated.
USAGE
}

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

require_commands() {
    local command_name
    for command_name in "$@"; do
        command -v "$command_name" >/dev/null || fail "Required command not found: $command_name"
    done
}

verify_installer() {
    local checksum
    checksum=$(sha256sum < "$1")
    [[ ${checksum%% *} == "$INSTALLER_SHA256" ]] || fail "SHA-256 mismatch for $1"
}

while (($#)); do
    case $1 in
        --reinstall) reinstall=true; shift ;;
        -h|--help) usage; exit 0 ;;
        *) fail "Unknown option: $1 (see --help)" ;;
    esac
done

(( EUID != 0 )) || fail 'Run as the logged-in desktop user, without sudo'
require_commands wine wineboot winecfg install mktemp

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/80dz"
prefix_file="$config_dir/wine-prefix"
PREFIX="${WINE_80DZ_PREFIX:-}"
if [[ -z $PREFIX && -r $prefix_file ]]; then
    PREFIX=$(<"$prefix_file")
fi
PREFIX="${PREFIX:-$HOME/.wine-80dz}"
app_exe="$PREFIX/drive_c/$APP_DIR_REL/80launch.exe"
export WINEPREFIX="$PREFIX"
export WINEDEBUG="${WINEDEBUG:--all}"

if [[ ! -f $PREFIX/system.reg ]]; then
    printf 'Creating Wine prefix %s ...\n' "$PREFIX"
    mkdir -p "$PREFIX"
    wineboot -i
fi

winecfg -v win10

# CEF renders Chinese through fontconfig, but Wine dialogs need a CJK font in
# the prefix. Copy distribution fonts when they are available.
fonts_dir="$PREFIX/drive_c/windows/Fonts"
install -d "$fonts_dir"
for font in \
    /usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc \
    /usr/share/fonts/wenquanyi/wqy-microhei.ttc
do
    [[ -f $font ]] || continue
    destination="$fonts_dir/$(basename "$font")"
    [[ -e $destination ]] || install -m644 "$font" "$destination"
done

temporary_file=''
trap 'if [[ -n $temporary_file ]]; then rm -f -- "$temporary_file"; fi' EXIT

if [[ -f $app_exe && $reinstall == false ]]; then
    printf '80对战平台 is already installed in %s; skipping the installer.\n' "$PREFIX"
else
    require_commands sha256sum
    installer="$DOWNLOAD_DIR/${INSTALLER_URL##*/}"
    if [[ ! -f $installer || $reinstall == true ]]; then
        require_commands curl
        install -d "$DOWNLOAD_DIR"
        printf 'Downloading %s ...\n' "$INSTALLER_URL"
        temporary_file=$(mktemp -- "$DOWNLOAD_DIR/.80dz-installer.XXXXXXXX")
        curl --fail --location --retry 3 --connect-timeout 20 --max-time 900 \
            --output "$temporary_file" "$INSTALLER_URL"
        verify_installer "$temporary_file"
        mv -fT -- "$temporary_file" "$installer"
        temporary_file=''
    fi
    verify_installer "$installer"
    printf 'Starting the installer. Click 立即安装, wait for 立即体验, then click it.\n'
    wine "$installer" /NCRC
fi

[[ -f $app_exe ]] || fail "Installation did not create $app_exe. Close the installer only after it finishes."

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
launcher="$HOME/.local/bin/80dz"
applications_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
install -d "$config_dir" "$applications_dir"
install -Dm755 "$script_dir/80dz-launcher" "$launcher"

temporary_file=$(mktemp -- "$config_dir/.wine-prefix.XXXXXXXX")
printf '%s\n' "$PREFIX" > "$temporary_file"
mv -fT -- "$temporary_file" "$prefix_file"
temporary_file=''

# Escape the quoted Exec argument, then apply the desktop entry string escapes.
desktop_exec=${launcher//\\/\\\\}
desktop_exec=${desktop_exec//\"/\\\"}
desktop_exec=${desktop_exec//\$/\\\$}
desktop_exec=${desktop_exec//\`/\\\`}
desktop_exec=${desktop_exec//%/%%}
desktop_exec=${desktop_exec//\\/\\\\}
desktop_exec=${desktop_exec//$'\t'/\\t}
desktop_exec=${desktop_exec//$'\n'/\\n}
desktop_exec=${desktop_exec//$'\r'/\\r}

temporary_file=$(mktemp -- "$applications_dir/.80dz.XXXXXXXX")
while IFS= read -r line; do
    if [[ $line == Exec=* ]]; then
        # Loaders may look up the command before expanding %% in its arguments.
        printf 'Exec=/bin/sh "%s" %%U\n' "$desktop_exec"
    else
        printf '%s\n' "$line"
    fi
done < "$script_dir/80dz.desktop" > "$temporary_file"
chmod 644 "$temporary_file"
mv -fT -- "$temporary_file" "$applications_dir/80dz.desktop"
temporary_file=''
update-desktop-database "$applications_dir" >/dev/null 2>&1 || true

printf '\nInstalled in %s\n' "$PREFIX"
printf 'Launch from the application menu or run: %q\n' "$launcher"
