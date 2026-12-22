#!/usr/bin/env bash
# One-time host setup for OliveTin power buttons. Run on evryfunk as a sudoer:
#   sudo bash olivetin/setup-host.sh
# Creates a no-shell user whose SSH key can ONLY ask for poweroff or reboot, and a sudoers rule limited to
# those two exact commands.
set -euo pipefail
CONF="${DOCKER_CONFIG_PATH:-/opt/docker_config}/olivetin"
PUID_USER="${PUID_USER:-1000}"; PGID_USER="${PGID_USER:-1000}"

id olivetin-ctl >/dev/null 2>&1 || useradd --system --create-home --shell /bin/sh --home-dir /var/lib/olivetin-ctl olivetin-ctl
# '*' = no valid password, but NOT "locked" (sshd with UsePAM no refuses locked accounts even for key logins)
usermod -p '*' olivetin-ctl

mkdir -p "$CONF/ssh"
[ -f "$CONF/ssh/id_ed25519" ] || ssh-keygen -q -t ed25519 -N "" -C olivetin -f "$CONF/ssh/id_ed25519"
touch "$CONF/ssh/known_hosts"
chown -R "$PUID_USER:$PGID_USER" "$CONF/ssh"; chmod 700 "$CONF/ssh"; chmod 600 "$CONF/ssh/id_ed25519"

# Forced command: whatever the client asks for, only "poweroff" or "reboot" is accepted (nothing else is run).
install -d -m 700 -o olivetin-ctl -g olivetin-ctl /var/lib/olivetin-ctl/.ssh
cat > /usr/local/bin/olivetin-power <<'WRAP'
#!/bin/sh
case "$SSH_ORIGINAL_COMMAND" in
  poweroff) exec sudo -n /usr/bin/systemctl poweroff ;;
  reboot)   exec sudo -n /usr/bin/systemctl reboot ;;
  *) echo "refused" >&2; exit 1 ;;
esac
WRAP
chmod 755 /usr/local/bin/olivetin-power

PUB=$(cat "$CONF/ssh/id_ed25519.pub")
echo "command=\"/usr/local/bin/olivetin-power\",restrict,from=\"172.16.0.0/12,127.0.0.1\" $PUB" \
  > /var/lib/olivetin-ctl/.ssh/authorized_keys
chown olivetin-ctl:olivetin-ctl /var/lib/olivetin-ctl/.ssh/authorized_keys; chmod 600 /var/lib/olivetin-ctl/.ssh/authorized_keys

echo 'olivetin-ctl ALL=(root) NOPASSWD: /usr/bin/systemctl poweroff, /usr/bin/systemctl reboot' > /etc/sudoers.d/olivetin-ctl
chmod 440 /etc/sudoers.d/olivetin-ctl; visudo -cf /etc/sudoers.d/olivetin-ctl
echo "Done. Test with: ssh -i $CONF/ssh/id_ed25519 olivetin-ctl@localhost bogus   (should print 'refused')"
