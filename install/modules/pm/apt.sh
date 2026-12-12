#!/usr/bin/env bash

if ! declare -f os_release_get >/dev/null; then
    source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../os_release.sh"
fi

# Debian 13 (trixie) and derivatives. Quickshell and Hyprland come from trixie-backports.
PM_BOOTSTRAP_TOOLS=(python3 jq curl git pciutils unzip fontconfig flatpak)

PM_EXTRA_PKGS=(fonts-jetbrains-mono fonts-font-awesome xdg-user-dirs xwayland pipewire-bin)
PM_SDDM_EXTRA_PKGS=()
PM_SDDM_WAYLAND_DEFAULT=false
PM_SDDM_CURSOR_FIX=false
PM_AUDIO_BUILD_PKGS=(g++ make pkg-config libpipewire-0.3-dev)

declare -A PM_PKG_MAP=(
    [kitty]="kitty"
    [zbar]="zbar-tools"
    [tesseract]="tesseract-ocr"
    [tesseract-data-eng]="tesseract-ocr-eng"
    [wl-clipboard]="wl-clipboard"
    [qt6-multimedia]="qml6-module-qtmultimedia"
    [jq]="jq"
    [ddcutil]="ddcutil"
    [bluez]="bluez"
    [networkmanager]="network-manager"
    [matugen]="matugen"
    [pipewire]="pipewire"
    [wireplumber]="wireplumber"
    [pipewire-pulse]="pipewire-pulse"
    [pipewire-alsa]="pipewire-alsa"
    [libpulse]="libpulse0"
    [python]="python3"
    [imagemagick]="imagemagick"
    [file]="file"
    [ffmpeg]="ffmpeg"
    [fastfetch]="fastfetch"
    [quickshell]="quickshell"
    [grim]="grim"
    [playerctl]="playerctl"
    [satty]="satty"
    [xdg-desktop-portal-gtk]="xdg-desktop-portal-gtk"
    [power-profiles-daemon]="power-profiles-daemon"
    [qt6-wayland]="qt6-wayland"
    [qt6ct]="qt6ct"
    [adwaita-icon-theme]="adwaita-icon-theme"
    [gpu-screen-recorder]="gpu-screen-recorder"
    [wf-recorder]="wf-recorder"
    [adw-gtk-theme]="adw-gtk3"
    [hyprland]="hyprland"
    [niri]="niri"
    [sway]="sway"
    [mangowm]="mangowm"
    [umbriel]="umbriel"
    [sddm]="sddm"
    [qt6-declarative]="qml6-module-qtquick"
    [qt6-svg]="libqt6svg6"
)

# Packages that live in trixie-backports
declare -A PM_BACKPORTS_MAP=(
    [quickshell]=1
    [hyprland]=1
)

PM_MATUGEN_MIN_MAJOR=4
PM_MATUGEN_REPO="InioX/matugen"

declare -A PM_RELEASE_MAP=(
    [matugen]="https://github.com/InioX/matugen/releases/download/v4.2.0/matugen-4.2.0-x86_64.tar.gz"
    [satty]="https://github.com/Satty-org/Satty/releases/latest/download/satty-x86_64-unknown-linux-gnu.tar.gz"
)

pm_supports_os() {
    local os_release id like
    os_release="$(os_release_path)"
    [ -f "$os_release" ] || return 1
    id="$(os_release_get ID "$os_release")"
    like="$(os_release_get ID_LIKE "$os_release")"
    case " ${id,,} ${like,,} " in
        *" debian "*) command -v apt-get &>/dev/null && return 0 ;;
    esac
    return 1
}

pm_prepare_repos() {
    # Enable trixie-backports on Debian 13 (needed for quickshell and hyprland), then refresh apt
    local os_release id codename
    os_release="$(os_release_path)"
    id="$(os_release_get ID "$os_release")"
    codename="$(os_release_get VERSION_CODENAME "$os_release")"
    if [ "${id,,}" = "debian" ] && [ "${codename,,}" = "trixie" ]; then
        if ! grep -rqs "trixie-backports" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null; then
            echo "deb http://deb.debian.org/debian trixie-backports main" | sudo tee /etc/apt/sources.list.d/serpantinum-backports.list >/dev/null
        fi
    fi
    sudo apt-get update || true
}

pm_install_adw_gtk3() {
    local url tmp
    url="$(curl -fsSL --connect-timeout 15 --retry 3 "https://api.github.com/repos/lassekongo83/adw-gtk3/releases/latest" 2>/dev/null \
        | jq -r ".assets[].browser_download_url" 2>/dev/null | grep -E "[.]tar[.]xz$" | head -n 1)"
    [ -n "$url" ] || return 1
    tmp="$(mktemp -d)"
    mkdir -p "$HOME/.local/share/themes"
    if curl -fsSL --connect-timeout 15 --retry 3 "$url" -o "$tmp/adw.tar.xz" && tar -xJf "$tmp/adw.tar.xz" -C "$HOME/.local/share/themes"; then
        rm -rf "$tmp"
        return 0
    fi
    rm -rf "$tmp"
    return 1
}

pm_bootstrap_install() {
    sudo apt-get install -y "$@"
}

pm_bootstrap_helper() {
    true
}

pm_full_upgrade() {
    sudo apt-get update >/dev/null 2>&1 || true
}

pm_resolve_name() {
    echo "${PM_PKG_MAP[$1]:-$1}"
}

pm_matugen_major() {
    local bin="$1" ver
    [ -x "$bin" ] || return 1
    ver="$("$bin" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1)"
    [ -n "$ver" ] || return 1
    echo "${ver%%.*}"
}

pm_matugen_ok() {
    local bin major
    for bin in "$HOME/.local/bin/matugen" "$(command -v matugen 2>/dev/null)"; do
        [ -n "$bin" ] || continue
        major="$(pm_matugen_major "$bin")" || continue
        [ "$major" -ge "$PM_MATUGEN_MIN_MAJOR" ] && return 0
    done
    return 1
}

pm_matugen_release_url() {
    local url
    url="$(curl -fsSL --connect-timeout 15 --retry 3 "https://api.github.com/repos/$PM_MATUGEN_REPO/releases/latest" 2>/dev/null \
        | jq -r '[.assets[] | select(.name | test("x86_64\\.tar\\.gz$"))][0].browser_download_url // empty' 2>/dev/null)"
    echo "${url:-${PM_RELEASE_MAP[matugen]}}"
}

pm_install_matugen() {
    pm_install_release_binary "$(pm_matugen_release_url)" matugen || return 1
    pm_matugen_ok
}

pm_dpkg_installed() {
    dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"
}

pm_missing_pkgs() {
    local pkg spec alt satisfied
    for pkg in "$@"; do
        if [ "$pkg" = "matugen" ]; then
            pm_matugen_ok || echo "$pkg"
            continue
        fi
        if [ "$pkg" = "adw-gtk-theme" ]; then
            if [ -d "$HOME/.local/share/themes/adw-gtk3" ] || [ -d /usr/share/themes/adw-gtk3 ]; then
                continue
            fi
            if command -v snap >/dev/null 2>&1 && snap list gtk-theme-adw-gtk3 >/dev/null 2>&1; then
                continue
            fi
            echo "$pkg"
            continue
        fi
        if [ "$pkg" = "gpu-screen-recorder" ]; then
            if command -v flatpak >/dev/null 2>&1 && { flatpak info --system com.dec05eba.gpu_screen_recorder >/dev/null 2>&1 || flatpak info --user com.dec05eba.gpu_screen_recorder >/dev/null 2>&1; }; then
                continue
            fi
            echo "$pkg"
            continue
        fi
        if [ -n "${PM_RELEASE_MAP[$pkg]:-}" ]; then
            if ! command -v "$pkg" &>/dev/null && [ ! -x "$HOME/.local/bin/$pkg" ]; then
                echo "$pkg"
            fi
            continue
        fi
        spec="$(pm_resolve_name "$pkg")"
        satisfied=false
        while IFS= read -r alt; do
            if pm_dpkg_installed "$alt"; then
                satisfied=true
                break
            fi
        done < <(tr '|' '\n' <<< "$spec")
        [ "$satisfied" = true ] || echo "$pkg"
    done
}

pm_is_installed() {
    pm_dpkg_installed "$(pm_resolve_name "$1" | cut -d'|' -f1)"
}

pm_install_release_binary() {
    local url="$1" binary="$2"
    local bin_dir="$HOME/.local/bin"
    local tmp found
    [ "$(uname -m)" = "x86_64" ] || return 1
    tmp="$(mktemp -d)"
    mkdir -p "$bin_dir"
    if curl -fsSL --connect-timeout 15 --retry 3 "$url" -o "$tmp/pkg.tar.gz" && tar -xzf "$tmp/pkg.tar.gz" -C "$tmp"; then
        found="$(find "$tmp" -type f -name "$binary" | head -n 1)"
        if [ -n "$found" ]; then
            install -m 0755 "$found" "$bin_dir/$binary"
            rm -rf "$tmp"
            return 0
        fi
    fi
    rm -rf "$tmp"
    return 1
}

pm_install_batch() {
    PM_BATCH_LEFT=("$@")
    local batch=() names=() rest=() pkg
    for pkg in "$@"; do
        if [ -n "${PM_RELEASE_MAP[$pkg]:-}" ] || [ -n "${PM_BACKPORTS_MAP[$pkg]:-}" ] || [ "$pkg" = "adw-gtk-theme" ] || [ "$pkg" = "gpu-screen-recorder" ]; then
            rest+=("$pkg")
        else
            batch+=("$pkg")
            names+=("$(pm_resolve_name "$pkg" | cut -d'|' -f1)")
        fi
    done
    [ ${#batch[@]} -gt 0 ] || return 0
    if sudo apt-get install -y "${names[@]}"; then
        for pkg in "${batch[@]}"; do
            echo -e "\n\e[32m[ OK ] $(t "installer.deps.install_ok" "pkg=$pkg")\e[0m"
        done
        PM_BATCH_LEFT=("${rest[@]}")
    fi
}

pm_install_pkg() {
    local pkg="$1"
    local spec target

    if [ "$pkg" = "matugen" ]; then
        pm_install_matugen
        return
    fi
    if [ "$pkg" = "adw-gtk-theme" ]; then
        pm_install_adw_gtk3
        return
    fi
    if [ "$pkg" = "gpu-screen-recorder" ]; then
        command -v flatpak >/dev/null 2>&1 || return 1
        sudo flatpak remote-add --system --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || return 1
        sudo flatpak install --system --noninteractive --assumeyes flathub com.dec05eba.gpu_screen_recorder
        return
    fi
    if [ -n "${PM_RELEASE_MAP[$pkg]:-}" ]; then
        pm_install_release_binary "${PM_RELEASE_MAP[$pkg]}" "$pkg"
        return
    fi
    spec="$(pm_resolve_name "$pkg")"
    target="${spec%%|*}"

    if [ -n "${PM_BACKPORTS_MAP[$pkg]:-}" ]; then
        sudo apt-get install -y -t trixie-backports "$target"
        return
    fi
    sudo apt-get install -y "$target"
}

pm_enable_display_manager() {
    local svc="$1" init_sys="$2"
    if [ "$init_sys" = "systemd" ]; then
        sudo systemctl enable --force "$svc.service" 2>/dev/null || true
    else
        enable_system_service "$svc" "$init_sys"
    fi
}

pm_disable_display_manager() {
    local svc="$1" init_sys="$2"
    if [ "$init_sys" = "systemd" ]; then
        sudo systemctl disable "$svc.service" 2>/dev/null || true
    else
        disable_system_service "$svc" "$init_sys"
    fi
}

pm_remove_pkg() {
    true
}

pm_remove_conflicting_pkg() {
    true
}

pm_upgrade_quickshell() {
    sudo apt-get install -y -t trixie-backports quickshell || true
}
