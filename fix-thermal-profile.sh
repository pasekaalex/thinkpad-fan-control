#!/bin/sh
# Sets ACPI platform_profile=balanced now AND on every boot.
# Fixes the recurring p14s overheating (profile reverts to "performance" on reboot).
# Run as root:  sudo sh /home/alex/fix-thermal-profile.sh
set -e

cat > /etc/systemd/system/platform-profile-balanced.service <<'EOF'
[Unit]
Description=Force ACPI platform_profile=balanced at boot
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo balanced > /sys/firmware/acpi/platform_profile'

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now platform-profile-balanced.service

echo "platform_profile now: $(cat /sys/firmware/acpi/platform_profile)"
