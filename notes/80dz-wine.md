# 80对战平台 on Wine

Tested on 2026-12-05 with CachyOS x86-64, a Wayland/KDE desktop, and
`wine-10.0-20260425 (CachyOS)`. These are workstation configuration notes; the
reusable installer is [`wine/80dz-setup.sh`](../wine/80dz-setup.sh).

80对战平台 (80 Battle Platform) is a Windows client for Warcraft III and Red
Alert online play. It ships a bundled CEF browser, an OBS-based recorder, and
game helpers. Keep it in a dedicated prefix: the payload is about 515 MB and
the app writes CEF caches, logs, and game files under its own directory.

## Isolated prefix

Create a dedicated prefix and configure it as Windows 10 for the client and its
CEF runtime:

```bash
export WINEPREFIX="$HOME/.wine-80dz"
wineboot -i
winecfg -v win10
wine cmd /c ver
```

The app's CEF UI uses fontconfig and renders Chinese correctly without extra
fonts. Wine's own dialogs do not, so copy a CJK font into the prefix:

```bash
install -m644 /usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc \
    "$WINEPREFIX/drive_c/windows/Fonts/"
```

WenQuanYi (`/usr/share/fonts/wenquanyi/wqy-microhei.ttc`) also works. The setup
script copies whichever of these distribution fonts exists. Restart Wine
programs after adding fonts.

## The installer's embedded CRC is wrong

Installer:

```text
https://80dzoss.80dzgame.com/installers/80duizhan_1.9.9.61_guanwang.exe
sha256 46109705805db28cba2d9bbfaeeb7cd1972e580ffb5f9e2ab19f722987b4c1b6
size   187709472 bytes
NSIS   3.12 Unicode (32-bit stub)
```

Running it normally under Wine shows a Chinese "installer integrity check
failed" dialog with Retry/Cancel. The file itself is not corrupted:

* `7zz t` extracts the embedded 184 MB `1.9.9.61.7z` payload and reports
  `Everything is Ok`.
* The Authenticode SHA-1 digest embedded in the PKCS#7 signature matches the
  PE hash, and the signer certificate names
  `上海魔之雨网络科技有限公司` (DigiCert Trusted G4 Code Signing RSA4096
  SHA384 2021 CA1).
* The NSIS first-header CRC field does not match the CRC of the file up to
  that field. This is a packaging/build problem, not a truncated download.

Verify the downloaded file against the pinned SHA-256 before running the
installer with `/NCRC`:

```bash
installer="$HOME/Downloads/80dz/80duizhan_1.9.9.61_guanwang.exe"
expected='46109705805db28cba2d9bbfaeeb7cd1972e580ffb5f9e2ab19f722987b4c1b6'
if checksum=$(sha256sum < "$installer") && [[ ${checksum%% *} == "$expected" ]]; then
    wine "$installer" /NCRC
else
    printf 'SHA-256 verification failed for %s\n' "$installer" >&2
fi
```

Do not use `/NCRC /S`. The vendor's installer does not support silent
installation: it creates temporary files, exits immediately with status 0, and
installs nothing. The GUI flow must be used.

## Install

1. Run the command above.
2. Leave the user-agreement checkbox checked.
3. Click 立即安装 (Install now).
4. Wait for the completion page, then click 立即体验 (Run now).

The installer writes to `C:\Program Files (x86)\80duizhan`, creates
`uninst.exe`, adds Start Menu entries (`80对战平台` and
`80对战平台卸载`), and drops `80对战平台.lnk` on the Public Desktop.

## Linux launcher

After a manual install, run the setup script from the repository as your desktop
user to add the Linux launcher and menu entry:

```bash
WINE_80DZ_PREFIX="$WINEPREFIX" wine/80dz-setup.sh
```

The setup script saves the selected prefix in
`${XDG_CONFIG_HOME:-$HOME/.config}/80dz/wine-prefix`. Later runs reuse it
unless you pass `WINE_80DZ_PREFIX`. They can refresh the shortcuts for an
installed client offline. The menu entry uses the launcher's absolute path and
is stored in `${XDG_DATA_HOME:-$HOME/.local/share}/applications`.

Run `~/.local/bin/80dz` or choose 80对战平台 from the application menu. For
either launch, an explicit `WINEPREFIX` overrides the saved prefix. Without a
saved prefix or an override, the launcher uses `~/.wine-80dz`. The desktop
entry uses the standard `applications-games` icon and sets `StartupWMClass`
to the Qt window class `steam_proton`.

## Runtime notes

The first launch logs:

```text
WebView2 Evergreen Runtime not available, hr=0x80070002
Browser backend selected: CEF, reason=webview2_evergreen_runtime_missing
```

This is expected: the app falls back to its bundled CEF (`CefView`) and the
login UI renders normally. CEF starts its DevTools endpoint on
`127.0.0.1:9000`.

The client is started as:

```text
C:\Program Files (x86)\80duizhan\80launch.exe -debug -noupdate \
    -workdir C:/Program Files (x86)/80duizhan/
```

The login screen offers WeChat QR login, automatic login, and other methods.
Account login and in-game play were not tested; they need a working account
and the relevant game client.

## Uninstall

Use the Start Menu's `80对战平台卸载` shortcut or
`C:\Program Files (x86)\80duizhan\uninst.exe`. To remove everything manually,
use your selected prefix path in place of `~/.wine-80dz` if you installed to a
custom location:

```bash
rm -rf "$HOME/.wine-80dz"
rm -f "$HOME/.local/bin/80dz" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/80dz/wine-prefix" \
      "${XDG_DATA_HOME:-$HOME/.local/share}/applications/80dz.desktop"
```

## Files

| Path | Purpose |
|:--|:--|
| `~/.wine-80dz` | Dedicated Wine prefix and the installed client |
| `~/.local/bin/80dz` | Linux launcher |
| `${XDG_CONFIG_HOME:-$HOME/.config}/80dz/wine-prefix` | Saved prefix for the launcher |
| `${XDG_DATA_HOME:-$HOME/.local/share}/applications/80dz.desktop` | Application-menu entry |
| `wine/80dz-setup.sh` | Reproducible prefix/install/launcher setup |
| `wine/80dz-launcher` | Launcher installed to `~/.local/bin` |
| `wine/80dz.desktop` | Template for the installed desktop entry |
