#!/usr/bin/env bash
#
# kde-plasma-rice :: setup-sddm.sh   (RUN AS ROOT)
#
# Themes the SDDM login greeter (the boot screen where you pick the session,
# language and user) to match the rice. Without any config SDDM falls back to a
# plain built-in greeter that clashes with the themed desktop and lock screen.
#
# It:
#   - selects the KDE "breeze" SDDM theme,
#   - uses a static ASCII Black Hole frame, copied to a system path the
#     unprivileged `sddm` user can actually read (it cannot read your /home),
#   - sets the Adwaita cursor.
#
# Usage:
#   sudo ./scripts/setup-sddm.sh [wallpaper]
#
# [wallpaper] is optional: an absolute path, or a filename inside wallpapers/.
# Defaults to assets/black-hole-login.png. The animation needs a user session
# and cannot run inside SDDM; the desktop service starts after KDE login.
#
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "This script must run as root:  sudo $0 $*" >&2
    exit 1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WP_DIR="$REPO_ROOT/wallpapers"
THEME="breeze"
THEME_DIR="/usr/share/sddm/themes/$THEME"
CURSOR="Adwaita"

[ -d "$THEME_DIR" ] || { echo "SDDM theme '$THEME' not found at $THEME_DIR (install the 'breeze' package)." >&2; exit 1; }

# ---- resolve wallpaper ----
WP="${1:-}"
if   [ -z "$WP" ];      then WP="$REPO_ROOT/assets/black-hole-login.png"
elif [ ! -e "$WP" ];    then WP="$WP_DIR/$WP"   # treat as a name inside wallpapers/
fi
[ -f "$WP" ] || { echo "Wallpaper not found: $WP" >&2; exit 1; }

# ---- install background somewhere the sddm user can read ----
DEST="$THEME_DIR/rice-background.${WP##*.}"
install -m 0644 "$WP" "$DEST"
echo "Installed background -> $DEST"

# ---- per-theme override (leaves the packaged theme.conf untouched) ----
cat > "$THEME_DIR/theme.conf.user" <<EOF
[General]
background=$DEST
type=image
EOF
echo "Wrote $THEME_DIR/theme.conf.user"

# ---- select the theme and cursor globally ----
install -d -m 0755 /etc/sddm.conf.d
cat > /etc/sddm.conf.d/10-rice.conf <<EOF
[Theme]
Current=$THEME
CursorTheme=$CURSOR
EOF
echo "Wrote /etc/sddm.conf.d/10-rice.conf"

echo
echo "Done. Reboot (or restart sddm) to see it."
echo "Preview without rebooting:  sddm-greeter-qt6 --test-mode --theme \"$THEME_DIR\""
