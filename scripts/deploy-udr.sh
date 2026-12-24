#!/bin/sh
# Build (optionally) and deploy an OpenWrt sysupgrade image to a UDR.
#
# Usage:
#   scripts/deploy-udr.sh [--build]
#
# Environment overrides:
#   ROUTER=192.168.0.1
#   SSH_KEY=$HOME/.ssh/id_ed25519
#   IMAGE=openwrt/bin/targets/mediatek/mt7622/...-squashfs-sysupgrade.bin
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
ROUTER=${ROUTER:-192.168.0.1}
SSH_KEY=${SSH_KEY:-$HOME/.ssh/id_ed25519}
KNOWN_HOSTS=${KNOWN_HOSTS:-$HOME/.ssh/known_hosts}
IMAGE=${IMAGE:-$ROOT/openwrt/bin/targets/mediatek/mt7622/openwrt-mediatek-mt7622-ubnt_unifi-udr-squashfs-sysupgrade.bin}
BACKUP_DIR=${BACKUP_DIR:-$ROOT/dumps}

BUILD=0
[ "${1:-}" = "--build" ] && BUILD=1

if [ "$BUILD" = 1 ]; then
	JOBS=$(nproc 2>/dev/null || echo 4)
	echo "==> Building OpenWrt"
	make -C "$ROOT/openwrt" -j"$JOBS"
fi

[ -f "$IMAGE" ] || {
	echo "error: image not found: $IMAGE" >&2
	exit 1
}

SSH="ssh -i $SSH_KEY -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KNOWN_HOSTS"
SCP="scp -O -i $SSH_KEY -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KNOWN_HOSTS"

mkdir -p "$BACKUP_DIR"

echo "==> Backing up router config"
backup="$BACKUP_DIR/udr-config-$(date +%Y%m%d-%H%M%S).tar.gz"
$SSH "root@$ROUTER" 'sysupgrade -b -' > "$backup"
echo "    $backup"

echo "==> Uploading image to router"
$SCP "$IMAGE" "root@$ROUTER:/tmp/sysupgrade.bin"

echo "==> Validating image on router"
$SSH "root@$ROUTER" 'sysupgrade -T /tmp/sysupgrade.bin'

echo "==> Starting sysupgrade"
$SSH "root@$ROUTER" 'sysupgrade /tmp/sysupgrade.bin' || true

echo "==> Waiting for router to reboot"
ok=0
for i in $(seq 1 90); do
	if $SSH -o ConnectTimeout=2 "root@$ROUTER" 'uptime' >/dev/null 2>&1; then
		ok=1
		break
	fi
	sleep 2
done

if [ "$ok" != 1 ]; then
	echo "error: router did not come back within timeout" >&2
	exit 1
fi

echo "==> Router is back"
$SSH "root@$ROUTER" 'uptime; cat /proc/cmdline'
echo "==> Deploy complete"
