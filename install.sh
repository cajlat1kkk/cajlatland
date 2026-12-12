#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

lang=${LC_ALL:-${LC_MESSAGES:-${LANG:-en}}}
lang=${lang%%[_.@-]*}
case "$lang" in
    ru)
        msg_root='Запустите установку от обычного пользователя с правом sudo.'
        msg_portable='Pacman не найден — включаю переносимый режим (--portable): устанавливаются пользовательские конфиги (~/.config, ~/.local).'
        msg_deps='Убедитесь, что через ваш пакетный менеджер установлены: hyprland, quickshell, kitty, awww/swww, wl-clipboard, python3.'
        ;;
    fr)
        msg_root='Lancez l’installation en tant qu’utilisateur normal avec sudo.'
        msg_portable='Pacman introuvable — passage en mode portable (--portable) : installation des configurations utilisateur (~/.config, ~/.local).'
        msg_deps='Assurez-vous que votre gestionnaire de paquets fournit : hyprland, quickshell, kitty, awww/swww, wl-clipboard, python3.'
        ;;
    de)
        msg_root='Starten Sie die Installation als normaler Benutzer mit sudo.'
        msg_portable='Pacman nicht gefunden — wechsle in den portablen Modus (--portable): Benutzerkonfigurationen (~/.config, ~/.local) werden installiert.'
        msg_deps='Stellen Sie sicher, dass Ihr Paketmanager Folgendes bereitstellt: hyprland, quickshell, kitty, awww/swww, wl-clipboard, python3.'
        ;;
    es)
        msg_root='Ejecuta la instalación como usuario normal con permisos sudo.'
        msg_portable='Pacman no encontrado — activando modo portátil (--portable): se instalará la configuración de usuario (~/.config, ~/.local).'
        msg_deps='Asegúrate de tener instalados con tu gestor de paquetes: hyprland, quickshell, kitty, awww/swww, wl-clipboard, python3.'
        ;;
    *)
        msg_root='Run the installer as a regular user with sudo privileges.'
        msg_portable='Pacman not found — using portable mode (--portable): installing user configs into ~/.config and ~/.local.'
        msg_deps='Make sure your package manager provides: hyprland, quickshell, kitty, awww/swww, wl-clipboard, python3.'
        ;;
esac

(( EUID != 0 )) || { echo "$msg_root" >&2; exit 1; }

if command -v pacman >/dev/null; then
    if [[ -f ${XDG_STATE_HOME:-$HOME/.local/state}/cajlatland/install-plan ]]; then
        exec ./setup install --noconfirm "$@"
    fi
    for option in "$@"; do
        case $option in
            --profile|--profile=*|--full|--shell-only|--portable)
                exec ./setup install --noconfirm "$@" ;;
        esac
    done
    exec ./setup install --noconfirm --skip-aur --skip-extras "$@"
fi

echo "$msg_portable"
echo "$msg_deps"
exec ./setup install --portable --noconfirm "$@"
