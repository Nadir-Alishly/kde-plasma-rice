#!/usr/bin/env bash
# Build/install ASCII Wallpaper and run it as a user service, without touching panels.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_DIR="${ASCII_WALLPAPER_SOURCE_DIR:-}"
REVISION="0b7bf0e5d947bb6b7ff8b20d5aafca771bf22055"
SOURCE_URL="https://github.com/7acini/ascii-wallpaper.git"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/kde-plasma-rice"
SERVICE="ascii-wallpapers.service"

usage() {
    printf 'Usage: %s [--source /path/to/ascii-wallpaper]\n' "$0"
    printf 'Uses a local checkout when supplied; otherwise downloads a pinned revision.\n'
}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --source) [[ $# -ge 2 ]] || { usage >&2; exit 2; }; SOURCE_DIR="$2"; shift 2 ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done

fail() { printf 'Wallpaper setup failed: %s\n' "$*" >&2; exit 1; }
log() { printf '==> %s\n' "$*"; }
[[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]] || fail 'run this script inside your KDE Plasma session.'
for tool in cmake c++ kpackagetool6 systemctl systemd-analyze qdbus6; do
    command -v "$tool" >/dev/null || fail "missing $tool (Arch: base-devel cmake qt6-base qt6-declarative kpackage)."
done
systemctl --user is-active --quiet plasma-workspace.target || fail 'the Plasma user session is not active.'
qd=(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript)
"${qd[@]}" 'print("ok")' >/dev/null || fail 'cannot communicate with plasmashell.'

SERVICE_WAS_ACTIVE=0
SERVICE_WAS_ENABLED=0
systemctl --user is-active --quiet "$SERVICE" && SERVICE_WAS_ACTIVE=1
systemctl --user is-enabled --quiet "$SERVICE" 2>/dev/null && SERVICE_WAS_ENABLED=1
CONFIG_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}/AsciiWallpapers"
CONFIG_FILE="$CONFIG_ROOT/ascii-wallpapers.conf"
LOCK_FILE="$CONFIG_ROOT/ascii-wallpapers/session.lock"
if [[ -f "$LOCK_FILE" && "$SERVICE_WAS_ACTIVE" -eq 0 ]]; then
    controller_pid=''
    IFS= read -r controller_pid < "$LOCK_FILE" || true
    if [[ "$controller_pid" =~ ^[0-9]+$ ]] && kill -0 "$controller_pid" 2>/dev/null; then
        fail 'close the ASCII Wallpaper preview before installing its service.'
    fi
fi

if [[ -n "$SOURCE_DIR" ]]; then
    SOURCE_DIR="$(cd "$SOURCE_DIR" && pwd)"
else
    command -v git >/dev/null || fail 'git is required to download ASCII Wallpaper.'
    SOURCE_DIR="$CACHE_DIR/ascii-wallpaper"
    mkdir -p "$CACHE_DIR"
    if [[ ! -e "$SOURCE_DIR" ]]; then
        git clone --no-checkout "$SOURCE_URL" "$SOURCE_DIR"
    else
        [[ "$(git -C "$SOURCE_DIR" remote get-url origin)" == "$SOURCE_URL" ]] || fail 'unexpected cache repository; use --source with your checkout.'
        [[ -z "$(git -C "$SOURCE_DIR" status --porcelain --untracked-files=no)" ]] || fail 'cached source has changes; use --source to build it explicitly.'
    fi
    git -C "$SOURCE_DIR" cat-file -e "$REVISION^{commit}" 2>/dev/null || git -C "$SOURCE_DIR" fetch origin "$REVISION"
    git -C "$SOURCE_DIR" checkout --detach "$REVISION"
fi
[[ -f "$SOURCE_DIR/CMakeLists.txt" && -f "$SOURCE_DIR/scripts/install-user-service.sh" ]] || fail 'invalid ASCII Wallpaper source directory.'

BUILD_DIR="$SOURCE_DIR/build"
log "Building ASCII Wallpaper from $SOURCE_DIR"
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release
cmake --build "$BUILD_DIR" --parallel 4
[[ -x "$BUILD_DIR/ascii-wallpapers" && -f "$BUILD_DIR/plasma/metadata.json" ]] || fail 'build did not produce the app and Plasma package.'

BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/kde-plasma-rice/backups"
mkdir -p "$BACKUP_ROOT"
BACKUP_DIR="$(mktemp -d "$BACKUP_ROOT/ascii-wallpaper.XXXXXXXX")"
if [[ -f "$CONFIG_FILE" ]]; then cp -p "$CONFIG_FILE" "$BACKUP_DIR/ascii-wallpapers.conf"; fi
"${qd[@]}" 'print(JSON.stringify(desktops().map(d=>({id:d.id,plugin:d.wallpaperPlugin}))))' > "$BACKUP_DIR/desktop-before.json"
printf 'active=%s\nenabled=%s\n' "$SERVICE_WAS_ACTIVE" "$SERVICE_WAS_ENABLED" > "$BACKUP_DIR/service-before.txt"

rollback() {
    local status=$?
    trap - ERR
    systemctl --user stop "$SERVICE" >/dev/null 2>&1 || true
    if [[ "$SERVICE_WAS_ENABLED" -eq 0 ]]; then systemctl --user disable "$SERVICE" >/dev/null 2>&1 || true; fi
    if [[ "$SERVICE_WAS_ACTIVE" -eq 1 ]]; then systemctl --user start "$SERVICE" || true; fi
    printf 'Wallpaper installation failed. Previous service state restored where possible. Backup: %s\n' "$BACKUP_DIR" >&2
    exit "$status"
}
trap rollback ERR
if [[ "$SERVICE_WAS_ACTIVE" -eq 1 ]]; then systemctl --user stop "$SERVICE"; fi

if kpackagetool6 --type Plasma/Wallpaper --show org.ascii.blackhole.art >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Wallpaper --upgrade "$BUILD_DIR/plasma"
else
    kpackagetool6 --type Plasma/Wallpaper --install "$BUILD_DIR/plasma"
fi

# Keep existing preferences; initialize the amber + white art on first install.
if [[ ! -e "$CONFIG_FILE" ]]; then
    mkdir -p "$CONFIG_ROOT"
    cat > "$CONFIG_FILE" <<'EOF'
[General]
brightness=1.3
characterSize=9
fps=30
palette=1
scene=1
speed=0.8
EOF
fi
bash "$SOURCE_DIR/scripts/install-user-service.sh" "$BUILD_DIR/ascii-wallpapers"

# Type=simple becomes active before the D-Bus apply completes; verify the desktop.
confirmed=0
for ((attempt=0;attempt<40;attempt++)); do
    if systemctl --user is-active --quiet "$SERVICE" && \
        [[ "$("${qd[@]}" 'print(desktops().length>0 && desktops().every(d=>d.wallpaperPlugin==="org.ascii.blackhole.art"))')" == "true" ]]; then
        confirmed=1
        break
    fi
    sleep 0.25
done
[[ "$confirmed" -eq 1 ]] || { printf 'Plasma did not confirm the wallpaper. Check journalctl --user -u %s.\n' "$SERVICE" >&2; false; }
trap - ERR
log "ASCII Wallpaper active and enabled at KDE login. Backup: $BACKUP_DIR"
log "Stop/restore: systemctl --user stop $SERVICE"
