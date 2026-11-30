#!/usr/bin/env bash
#
# kde-plasma-rice :: apply-rice.sh
#
# Applies the rice on a running KDE Plasma 6 session (Wayland or X11), on a
# current Arch Linux install. It installs the vendored custom themes, the
# Flatery-Black icons and writes the matching appearance settings, then builds
# the panels and wallpaper slideshow via Plasma scripting.
#
# It only touches your own user config (~/.config, ~/.local/share) and never
# needs root. Re-running it is safe (idempotent) for everything except the
# panel layout, which is always rebuilt (see scripts/setup-panels.js).
#
# Usage:
#   ./scripts/apply-rice.sh            # install themes + settings + panels
#   ./scripts/apply-rice.sh --no-panels # skip the panel/wallpaper rebuild
#
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEMES_DIR="$REPO_ROOT/custom themes"
WALLPAPER_DIR="$REPO_ROOT/wallpapers"

# ---- appearance targets --------------------------------------------------
PLASMA_STYLE="ROUNDED-COLOR-OPAQUE-CUSTOM"
DECORATION="Sweet-Dark-transparent-Custom"
ICON_THEME="Flatery-Black"
CURSOR_THEME="Adwaita"
APP_STYLE="Breeze"
LOOKANDFEEL="org.kde.breezedark.desktop"

DO_PANELS=1
[ "${1:-}" = "--no-panels" ] && DO_PANELS=0

# ---- tool resolution (Plasma 6 first, fall back to Plasma 5) -------------
kw() { if command -v kwriteconfig6 >/dev/null 2>&1; then kwriteconfig6 "$@"; else kwriteconfig5 "$@"; fi; }
qd() { if command -v qdbus6       >/dev/null 2>&1; then qdbus6 "$@";       else qdbus "$@";       fi; }

log()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }

install_themes() {
    log "Installing custom Plasma style -> ~/.local/share/plasma/desktoptheme/$PLASMA_STYLE"
    mkdir -p "$HOME/.local/share/plasma/desktoptheme"
    rm -rf "$HOME/.local/share/plasma/desktoptheme/$PLASMA_STYLE"
    cp -r "$THEMES_DIR/$PLASMA_STYLE" "$HOME/.local/share/plasma/desktoptheme/"

    log "Installing Aurorae window decoration -> ~/.local/share/aurorae/themes/$DECORATION"
    mkdir -p "$HOME/.local/share/aurorae/themes"
    rm -rf "$HOME/.local/share/aurorae/themes/$DECORATION"
    cp -r "$THEMES_DIR/$DECORATION" "$HOME/.local/share/aurorae/themes/"
}

install_icons() {
    if [ -d "/usr/share/icons/$ICON_THEME" ] || [ -d "$HOME/.local/share/icons/$ICON_THEME" ]; then
        log "Icon theme $ICON_THEME already installed"
        return
    fi
    if ! command -v git >/dev/null 2>&1; then
        warn "git not available; skipping $ICON_THEME icons (install them from the KDE store)"
        return
    fi
    log "Fetching $ICON_THEME icons from github.com/cbrnix/Flatery"
    local tmp; tmp="$(mktemp -d)"
    if git clone --depth 1 https://github.com/cbrnix/Flatery.git "$tmp/Flatery" >/dev/null 2>&1; then
        mkdir -p "$HOME/.local/share/icons"
        cp -r "$tmp/Flatery/$ICON_THEME" "$HOME/.local/share/icons/"
        command -v gtk-update-icon-cache >/dev/null 2>&1 \
            && gtk-update-icon-cache "$HOME/.local/share/icons/$ICON_THEME" >/dev/null 2>&1 || true
    else
        warn "Could not fetch Flatery icons (offline?); install $ICON_THEME from the KDE store"
    fi
    rm -rf "$tmp"
}

write_appearance() {
    log "Writing appearance settings (plasma style, decoration, cursor, app style, icons, global theme)"
    kw --file plasmarc   --group Theme                   --key name              "$PLASMA_STYLE"
    kw --file kwinrc     --group org.kde.kdecoration2    --key library           "org.kde.kwin.aurorae"
    kw --file kwinrc     --group org.kde.kdecoration2    --key theme             "__aurorae__svg__$DECORATION"
    kw --file kcminputrc --group Mouse                   --key cursorTheme       "$CURSOR_THEME"
    kw --file kdeglobals --group KDE                     --key widgetStyle       "$APP_STYLE"
    kw --file kdeglobals --group Icons                   --key Theme             "$ICON_THEME"
    kw --file kdeglobals --group KDE                     --key LookAndFeelPackage "$LOOKANDFEEL"
}

apply_live() {
    if command -v plasma-apply-desktoptheme >/dev/null 2>&1; then
        log "Applying Plasma style on the live session"
        plasma-apply-desktoptheme "$PLASMA_STYLE" || warn "plasma-apply-desktoptheme failed"
    fi
    local helper
    helper="$(find /usr/lib /usr/lib64 /usr/libexec -name plasma-changeicons 2>/dev/null | head -1 || true)"
    [ -n "${helper:-}" ] && "$helper" "$ICON_THEME" >/dev/null 2>&1 || true
    qd org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
}

setup_panels_and_wallpaper() {
    if ! qd org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'print("ok")' >/dev/null 2>&1; then
        warn "plasmashell is not running; skipping panels + wallpaper."
        warn "Run this script again from inside a Plasma session to build the panels."
        return
    fi
    log "Building panels (top bar + bottom dock) and wallpaper slideshow"
    local js
    js="$(cat "$REPO_ROOT/scripts/setup-panels.js")"
    js="${js//@@WALLPAPER_DIR@@/$WALLPAPER_DIR}"
    qd org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$js" >/dev/null \
        || warn "panel script failed"
}

main() {
    install_themes
    install_icons
    write_appearance
    apply_live
    [ "$DO_PANELS" -eq 1 ] && setup_panels_and_wallpaper
    log "Done. If icons or window borders didn't update, log out and back in."
}

main "$@"
