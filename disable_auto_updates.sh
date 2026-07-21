#!/usr/bin/env bash

# disable_auto_updates.sh
# Disables automatic OS package updates on:
# - Ubuntu / Debian
# - RHEL / CentOS / Rocky Linux / AlmaLinux / CloudLinux

set -Eeuo pipefail

if [[ ${EUID} -ne 0 ]]; then
    echo "ERROR: Run as root: sudo bash $0"
    exit 1
fi

if [[ ! -r /etc/os-release ]]; then
    echo "ERROR: /etc/os-release not found; unsupported system."
    exit 1
fi

# shellcheck disable=SC1091
source /etc/os-release

OS_ID="${ID:-unknown}"
OS_LIKE="${ID_LIKE:-}"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

unit_exists() {
    systemctl cat "$1" >/dev/null 2>&1
}

disable_unit() {
    local unit="$1"

    if unit_exists "$unit"; then
        echo "  - Disabling and masking: $unit"
        systemctl disable --now "$unit" >/dev/null 2>&1 || true
        systemctl mask "$unit" >/dev/null 2>&1 || true
    else
        echo "  - Not installed: $unit"
    fi
}

backup_file() {
    local file="$1"

    if [[ -f "$file" ]]; then
        cp -a "$file" "${file}.bak-${TIMESTAMP}"
    fi
}

set_boolean_no() {
    local file="$1"
    local key="$2"

    [[ -f "$file" ]] || return 0

    if grep -Eq "^[[:space:]]*${key}[[:space:]]*=" "$file"; then
        sed -Eri \
            "s|^[[:space:]]*${key}[[:space:]]*=.*|${key} = no|" \
            "$file"
    fi
}

verify_units() {
    local unit
    local status
    local enabled

    echo
    echo "Verification"
    echo "--------------------------------------------------------------------------"
    printf '%-38s %-15s %s\n' "UNIT" "ACTIVE" "ENABLED"

    for unit in "$@"; do
        status="$(systemctl is-active "$unit" 2>/dev/null || true)"
        enabled="$(systemctl is-enabled "$unit" 2>/dev/null || true)"

        [[ -n "$status" ]] || status="not-found"
        [[ -n "$enabled" ]] || enabled="not-found"

        printf '%-38s %-15s %s\n' "$unit" "$status" "$enabled"
    done

    echo "--------------------------------------------------------------------------"
}

disable_apt_updates() {
    local units=(
        apt-daily.timer
        apt-daily-upgrade.timer
        apt-daily.service
        apt-daily-upgrade.service
        unattended-upgrades.service
    )

    echo "Detected Debian-family system: ${PRETTY_NAME:-$OS_ID}"
    echo "Disabling APT automatic updates..."

    for unit in "${units[@]}"; do
        disable_unit "$unit"
    done

    backup_file /etc/apt/apt.conf.d/99-disable-auto-updates

    cat > /etc/apt/apt.conf.d/99-disable-auto-updates <<'EOF'
APT::Periodic::Enable "0";
APT::Periodic::Update-Package-Lists "0";
APT::Periodic::Download-Upgradeable-Packages "0";
APT::Periodic::AutocleanInterval "0";
APT::Periodic::Unattended-Upgrade "0";
EOF

    systemctl daemon-reload

    verify_units "${units[@]}"

    echo
    echo "APT effective configuration:"
    apt-config dump 2>/dev/null |
        grep -E '^APT::Periodic::' || true

    echo
    echo "Manual update command:"
    echo "  apt update && apt upgrade"
}

disable_rhel_updates() {
    local units=(
        dnf-automatic.timer
        dnf-automatic-download.timer
        dnf-automatic-install.timer
        dnf-automatic-notifyonly.timer
        yum-cron.service
        yum-cron.timer
    )

    local config

    echo "Detected RHEL-family system: ${PRETTY_NAME:-$OS_ID}"
    echo "Disabling DNF/YUM automatic updates..."

    for unit in "${units[@]}"; do
        disable_unit "$unit"
    done

    # Defense in depth: prevent updates if a timer is later unmasked.
    for config in \
        /etc/dnf/automatic.conf \
        /etc/yum/yum-cron.conf \
        /etc/yum/yum-cron-hourly.conf
    do
        if [[ -f "$config" ]]; then
            echo "  - Updating configuration: $config"
            backup_file "$config"
            set_boolean_no "$config" download_updates
            set_boolean_no "$config" apply_updates
        fi
    done

    systemctl daemon-reload

    verify_units "${units[@]}"

    echo
    echo "Automatic update configuration:"
    grep -HEn \
        '^[[:space:]]*(download_updates|apply_updates)[[:space:]]*=' \
        /etc/dnf/automatic.conf \
        /etc/yum/yum-cron.conf \
        /etc/yum/yum-cron-hourly.conf \
        2>/dev/null || true

    echo
    echo "Manual update command:"

    if command -v dnf >/dev/null 2>&1; then
        echo "  dnf upgrade"
    else
        echo "  yum update"
    fi
}

case " ${OS_ID} ${OS_LIKE} " in
    *" debian "*|*" ubuntu "*)
        disable_apt_updates
        ;;

    *" rhel "*|*" centos "*|*" rocky "*|*" almalinux "*|*" cloudlinux "*|*" fedora "*)
        disable_rhel_updates
        ;;

    *)
        echo "ERROR: Unsupported distribution: ${PRETTY_NAME:-$OS_ID}"
        exit 1
        ;;
esac

echo
echo "Remaining package-related timers:"
systemctl list-timers --all --no-pager 2>/dev/null |
    grep -Ei 'apt|unattended|dnf|yum|packagekit' ||
    echo "  None found."

echo
echo "Done. Automatic OS package updates are disabled."
