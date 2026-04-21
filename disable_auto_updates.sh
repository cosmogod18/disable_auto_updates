#!/bin/bash

echo "[+] Disabling unattended-upgrades..."
systemctl stop unattended-upgrades 2>/dev/null
systemctl disable unattended-upgrades 2>/dev/null

echo "[+] Disabling apt periodic updates..."
cat < /etc/apt/apt.conf.d/20auto-upgrades
APT::Periodic::Update-Package-Lists "0";
APT::Periodic::Download-Upgradeable-Packages "0";
APT::Periodic::AutocleanInterval "0";
APT::Periodic::Unattended-Upgrade "0";
EOF

echo "[+] Masking apt daily services..."
systemctl stop apt-daily.service apt-daily.timer 2>/dev/null
systemctl stop apt-daily-upgrade.service apt-daily-upgrade.timer 2>/dev/null

systemctl disable apt-daily.service apt-daily.timer 2>/dev/null
systemctl disable apt-daily-upgrade.service apt-daily-upgrade.timer 2>/dev/null

systemctl mask apt-daily.service apt-daily.timer 2>/dev/null
systemctl mask apt-daily-upgrade.service apt-daily-upgrade.timer 2>/dev/null

echo "[+] Removing unattended-upgrades package (optional but recommended)..."
apt-get -y remove unattended-upgrades

echo "[+] Done. All automatic updates are disabled."
