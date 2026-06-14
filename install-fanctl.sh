#!/usr/bin/env bash
# Installs the waybar fan widget's root helper + PERMANENT scoped sudoers entry.
# Run with: sudo bash /home/alex/thinkfan-setup/install-fanctl.sh
# Unlike the temporary grants, this entry STAYS (the widget needs it on every
# click). It is scoped to exactly one root-owned script. Uninstall:
#   sudo rm /etc/sudoers.d/fanctl /usr/local/bin/fanctl
set -euo pipefail

install -o root -g root -m 755 /home/alex/thinkfan-setup/fanctl /usr/local/bin/fanctl

cat > /etc/sudoers.d/fanctl <<'EOF'
alex ALL=(root) NOPASSWD: /usr/local/bin/fanctl
EOF
chmod 440 /etc/sudoers.d/fanctl

if visudo -cf /etc/sudoers.d/fanctl; then
    echo "fanctl installed; sudoers entry active (permanent, scoped to /usr/local/bin/fanctl)"
else
    rm -f /etc/sudoers.d/fanctl
    echo "sudoers validation FAILED — entry removed, sudo untouched." >&2
    exit 1
fi
