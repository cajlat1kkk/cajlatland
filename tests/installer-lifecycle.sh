#!/usr/bin/env bash
# Run as a non-root user on Arch with the dependencies from Checks installed.
set -euo pipefail

source_repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if (( EUID == 0 )) || [[ ! -e /etc/arch-release ]]; then
    printf '%s\n' 'Run the lifecycle test as a non-root user on Arch Linux.' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME=$work/home
export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share
export XDG_STATE_HOME=$HOME/.local/state XDG_CACHE_HOME=$HOME/.cache
export XDG_RUNTIME_DIR=$work/run
export CAJLATLAND_ROOT=$work/system
export NO_COLOR=1
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
mkdir -p "$HOME" "$CAJLATLAND_ROOT"
install -d -m 700 "$XDG_RUNTIME_DIR"

fail() {
    printf 'Lifecycle check failed: %s\n' "$*" >&2
    exit 1
}

same() {
    cmp -s -- "$1" "$2" || fail "expected identical files: $1 and $2"
}

commit() {
    git -C "$upstream" -c user.name='Cajlatland CI' -c user.email='ci@example.invalid' commit -qm "$1"
}

upstream=$work/upstream
checkout=$work/checkout
git init -q --initial-branch=main "$upstream"
git -c safe.directory="$source_repo" -C "$source_repo" archive HEAD | tar -xf - -C "$upstream"
# A controlled update exercises the real Git pull and merge behaviour on every
# commit, including commits that do not themselves change installed files.
retired=.config/quickshell/ci-retired.txt
printf 'Retired fixture\n' > "$upstream/home/$retired"
git -C "$upstream" add -A
commit 'Initial test release'
git clone -q "$upstream" "$checkout"

cd "$checkout"
config=.config/quickshell/settings/KeysSection.qml
edited=.config/hypr/modules/keybinds.lua
preexisting=.config/quickshell/settings/SettingsWindow.qml
install -D /dev/null "$HOME/$preexisting"
printf '// Local settings window before installation\n' > "$HOME/$preexisting"
cp "$HOME/$preexisting" "$work/preexisting.qml"

# Dependencies already come from the clean Arch job. System files are
# deployed to CAJLATLAND_ROOT. Session plugins need a running compositor.
install_flags=(--skip-packages --skip-plugins --skip-extras --noconfirm)
./install.sh "${install_flags[@]}"
same "home/$config" "$HOME/$config"
same "home/$preexisting" "$HOME/$preexisting"
same "home/$retired" "$HOME/$retired"
state=$XDG_STATE_HOME/cajlatland
qs_state=$XDG_STATE_HOME/quickshell
[[ -s $state/version && -s $state/home.manifest ]] || fail 'missing installer state'
system_file=etc/systemd/logind.conf.d/10-cajlatland.conf
[[ -s $state/system.manifest ]] || fail 'missing system manifest'
same "system/$system_file" "$CAJLATLAND_ROOT/$system_file"

# Write user state in the same formats used by the desktop and set a custom
# config override that must survive future deployments.
install -D /dev/null "$XDG_DATA_HOME/applications/cajlatland-smoke-browser.desktop"
cat > "$XDG_DATA_HOME/applications/cajlatland-smoke-browser.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Cajlatland Smoke Browser
Exec=/usr/bin/true
Categories=Network;WebBrowser;
DESKTOP
printf 'browser\tcajlatland-smoke-browser\n' > "$qs_state/shortcut-apps.tsv"
printf 'Shell · Open the launcher\tSUPER + F10\n' > "$qs_state/keys.tsv"
wallpaper=$XDG_DATA_HOME/wallpapers/ci-wallpaper.jpeg
install -D "home/.local/share/wallpapers/japanese-castle-full-moon.jpeg" "$wallpaper"
python3 - "$qs_state/settings.json" "$wallpaper" <<'PYTHON'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
settings = json.loads(path.read_text())
# Model a returning user who has already chosen a language. An empty
# language triggers first-run detection and a settings rewrite on startup.
settings["language"] = "en"
settings["keys"] = {"Shell · Open the launcher": "SUPER + F10"}
settings["wallpaperFavourites"] = [sys.argv[2]]
path.write_text(json.dumps(settings, ensure_ascii=False))
path.with_name("state.json").write_text(json.dumps({"currentWallpaper": sys.argv[2]}))
PYTHON
ln -s "$wallpaper" "$qs_state/current-wallpaper"
for file in settings.json state.json shortcut-apps.tsv keys.tsv; do
    cp "$qs_state/$file" "$work/$file"
done
cp "$wallpaper" "$work/wallpaper.jpeg"
printf '\n-- User edit kept during update\n' >> "$HOME/$edited"
cp "$HOME/$edited" "$work/edited.lua"
printf 'return {} -- User override\n' > "$HOME/.config/hypr/custom/ci-override.lua"
cp "$HOME/.config/hypr/custom/ci-override.lua" "$work/override.lua"

printf '\n// Updated in the next release\n' >> "$upstream/home/$config"
printf '\n-- Upstream edit for the next release\n' >> "$upstream/home/$edited"
git -C "$upstream" rm -q "home/$retired"
git -C "$upstream" add "home/$config" "home/$edited"
commit 'Update managed files'
cp "$state/install-plan" "$work/install-plan"
./setup update --noconfirm
same "$work/install-plan" "$state/install-plan"

[[ $(git rev-parse HEAD) == "$(git -C "$upstream" rev-parse HEAD)" ]] || fail 'the updater did not pull the new release'
same "home/$config" "$HOME/$config"
same "$work/edited.lua" "$HOME/$edited"
same "home/$edited" "$HOME/$edited.new"
[[ ! -e $HOME/$retired ]] || fail 'retired managed file still exists'

check_preferences() {
    for file in settings.json state.json shortcut-apps.tsv; do
        same "$work/$file" "$qs_state/$file"
    done
    # QuickShell adds a comment header when it serializes the shortcuts.
    same <(grep -v '^#' "$work/keys.tsv") <(grep -v '^#' "$qs_state/keys.tsv")
    same "$work/wallpaper.jpeg" "$wallpaper"
    [[ -L $qs_state/current-wallpaper && $(readlink "$qs_state/current-wallpaper") == "$wallpaper" ]] \
        || fail 'the active wallpaper link was changed'
    same "$work/override.lua" "$HOME/.config/hypr/custom/ci-override.lua"
}
check_preferences

Hyprland --verify-config --config "$HOME/.config/hypr/hyprland.lua"
smoke=$HOME/.config/quickshell/ci-settings.qml
cp "$source_repo/tests/settings-smoke.qml" "$smoke"
if ! timeout 30s dbus-run-session -- env QT_QPA_PLATFORM=offscreen CI_TEST_WALLPAPER="$wallpaper" quickshell -p "$smoke" > "$work/quickshell.log" 2>&1 \
    || ! grep -q CAJLATLAND_SETTINGS_SMOKE_OK "$work/quickshell.log"; then
    cat "$work/quickshell.log" >&2
    fail 'the installed settings did not open with the expected preferences'
fi
rm -- "$smoke"

./setup uninstall --noconfirm
[[ ! -e $state/install-plan ]] || fail 'install plan left behind'
[[ ! -e $HOME/$config && ! -e $state/home.manifest ]] || fail 'unchanged installed files remain after uninstall'
[[ ! -e $CAJLATLAND_ROOT/$system_file && ! -e $state/system.manifest ]] || fail 'system files remain in the test root'
same "$work/preexisting.qml" "$HOME/$preexisting"
same "$work/edited.lua" "$HOME/$edited"
check_preferences
printf '%s\n' 'Install, update, settings smoke test, and uninstall passed.'
