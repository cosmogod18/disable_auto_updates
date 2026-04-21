#!/bin/bash

# disable_auto_updates.sh
# Disables all automatic updates on Ubuntu 24

set -e

# Must run as root
if [[ $EUID -ne 0 ]]; then
  echo "❌ Please run as root: sudo bash $0"
  exit 1
fi

echo "🔧 Disabling automatic updates on Ubuntu..."

# 1. Stop and disable unattended-upgrades service
echo "[1/3] Disabling unattended-upgrades service..."
systemctl stop unattended-upgrades 2>/dev/null || true
systemctl disable unattended-upgrades 2>/dev/null || true

# 2. Stop and disable APT timers
echo "[2/3] Disabling APT daily timers..."
systemctl stop apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
systemctl disable apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true

# 3. Write APT periodic config
echo "[3/3] Updating APT auto-upgrade config..."
cat > /etc/apt/apt.conf.d/20auto-upgrades <<EOF
APT::Periodic::Update-Package-Lists "0";
APT::Periodic::Download-Upgradeable-Packages "0";
APT::Periodic::AutocleanInterval "0";
APT::Periodic::Unattended-Upgrade "0";
EOF

echo ""
echo "✅ Done! Verifying status..."
echo "-------------------------------------------"
for unit in apt-daily.timer apt-daily-upgrade.timer unattended-upgrades; do
  STATUS=$(systemctl is-active "$unit" 2>/dev/null || echo "inactive")
  ENABLED=$(systemctl is-enabled "$unit" 2>/dev/null || echo "disabled")
  printf "%-35s active=%-10s enabled=%s\n" "$unit" "$STATUS" "$ENABLED"
done
echo "-------------------------------------------"
echo "⚠️  Remember to run updates manually:"
echo "    sudo apt update && sudo apt upgrade"
