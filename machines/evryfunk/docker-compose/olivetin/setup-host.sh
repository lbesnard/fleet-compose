#!/usr/bin/env bash
# One-time host setup for OliveTin power buttons. Run on evryfunk as a sudoer:
#   sudo bash olivetin/setup-host.sh
# Creates a no-shell user whose SSH key can ONLY ask for poweroff, reboot or mount-disks, and a sudoers rule limited to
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

# Forced command: whatever the client asks for, only "poweroff", "reboot" or "mount-disks" is accepted (nothing else is run).
install -d -m 700 -o olivetin-ctl -g olivetin-ctl /var/lib/olivetin-ctl/.ssh
cat > /usr/local/bin/olivetin-power <<'WRAP'
#!/bin/sh
case "$SSH_ORIGINAL_COMMAND" in
  poweroff) exec sudo -n /usr/bin/systemctl poweroff ;;
  reboot)   exec sudo -n /usr/bin/systemctl reboot ;;
  mount-disks) exec sudo -n /usr/local/bin/olivetin-mount-disks ;;
  *) echo "refused" >&2; exit 1 ;;
esac
WRAP
chmod 755 /usr/local/bin/olivetin-power

# Mounts the (noauto in /etc/fstab) data disks, checks them, then restarts the compose stack in the background.
# Root-owned and takes no input. Keep it in /usr/local/bin, never in the (user-writable) repo.
# Services using network_mode: service:<vpn container>. They race their VPN container when everything restarts at once,
# so they are restarted again once it is up. Keep in sync with docker-compose.yml.
NETDEPS="${NETDEPS:-transmission flaresolverr-fr}"
COMPOSE_DIR="${COMPOSE_DIR:-/home/lbesnard/github_repo/fleet-compose/machines/evryfunk/docker-compose}"
cat > /usr/local/bin/olivetin-mount-disks <<MOUNT
#!/bin/bash
set -u
DISKS="/media/efunk_4tb_1 /media/efunk_6tb_1"
fail=0
for d in \$DISKS; do
  if mountpoint -q "\$d"; then echo "OK (déjà monté): \$d"; continue; fi
  if mount "\$d" 2>&1 && mountpoint -q "\$d"; then echo "OK (monté): \$d"; else echo "ERREUR: impossible de monter \$d" >&2; fail=1; fi
done
if [ "\$fail" -ne 0 ]; then echo "Un disque n'est pas monté: les services ne sont PAS redémarrés. Contacter Laurent." >&2; exit 1; fi
cd "$COMPOSE_DIR" || exit 1
# Everything except olivetin itself (restarting it would kill this very job's output). Detached so a traefik restart can't cut it.
systemd-run --quiet --unit="olivetin-restart-\$(date +%s)" --no-block /bin/bash -c \
  'cd "$COMPOSE_DIR" && docker compose config --services | grep -vx olivetin | xargs docker compose restart; sleep 20; docker compose restart $NETDEPS; docker compose start'
echo "Disques montés. Les services redémarrent: patienter 2 à 3 minutes."
MOUNT
chmod 755 /usr/local/bin/olivetin-mount-disks

PUB=$(cat "$CONF/ssh/id_ed25519.pub")
echo "command=\"/usr/local/bin/olivetin-power\",restrict,from=\"172.16.0.0/12,127.0.0.1\" $PUB" \
  > /var/lib/olivetin-ctl/.ssh/authorized_keys
chown olivetin-ctl:olivetin-ctl /var/lib/olivetin-ctl/.ssh/authorized_keys; chmod 600 /var/lib/olivetin-ctl/.ssh/authorized_keys

echo 'olivetin-ctl ALL=(root) NOPASSWD: /usr/bin/systemctl poweroff, /usr/bin/systemctl reboot, /usr/local/bin/olivetin-mount-disks' > /etc/sudoers.d/olivetin-ctl
chmod 440 /etc/sudoers.d/olivetin-ctl; visudo -cf /etc/sudoers.d/olivetin-ctl
echo "Done. Test with: ssh -i $CONF/ssh/id_ed25519 olivetin-ctl@localhost bogus   (should print 'refused')"
