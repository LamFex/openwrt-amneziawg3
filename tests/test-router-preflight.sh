#!/usr/bin/env bash
set -euo pipefail

REPOSITORY_ROOT="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
TEST_TMP="$(mktemp -d "${TMPDIR:-/tmp}/awg3-router-preflight.XXXXXX")"
trap 'case "$TEST_TMP" in "${TMPDIR:-/tmp}"/awg3-router-preflight.*) rm -rf -- "$TEST_TMP" ;; esac' EXIT

cd "$REPOSITORY_ROOT"
command -v sha256sum >/dev/null 2>&1 || {
	echo 'sha256sum is required for router preflight fixture tests.' >&2
	exit 1
}

root="${TEST_TMP}/root"
mockbin="${TEST_TMP}/mockbin"
mock_log="${TEST_TMP}/commands.log"
rendered="${TEST_TMP}/router-preflight.sh"
output="${TEST_TMP}/output"
mkdir -p "$root/etc/init.d" "$root/tmp/sysinfo" "$root/usr/bin" \
	"$root/var/run" "$mockbin"

cat > "$root/etc/openwrt_release" <<'EOF'
DISTRIB_RELEASE='25.12.5'
DISTRIB_TARGET='mediatek/filogic'
DISTRIB_ARCH='aarch64_cortex-a53'
EOF
printf '%s\n' 'Cudy TR3000 v1' > "$root/tmp/sysinfo/model"
printf '%s\n' 'cudy,tr3000-v1' > "$root/tmp/sysinfo/board_name"
printf '%s\n' '#!/bin/sh' 'printf "%s\n" running' \
	> "$root/etc/init.d/network"
chmod 0755 "$root/etc/init.d/network"
for filename in amneziawg-go awg awg-quick awg3 awg-quick3; do
	printf '#!/bin/sh\nexit 0\n' > "$root/usr/bin/$filename"
	chmod 0755 "$root/usr/bin/$filename"
done

cat > "$mockbin/uname" <<'EOF'
#!/bin/sh
printf 'uname %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
case "${1:-}" in
	-r) printf '%s\n' '6.12.94' ;;
	-m) printf '%s\n' 'aarch64' ;;
	*) exit 2 ;;
esac
EOF
cat > "$mockbin/apk" <<'EOF'
#!/bin/sh
printf 'apk %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
case "$*" in
	--version) printf '%s\n' 'apk-tools 3.0.5, fixture build' ;;
	--print-arch) printf '%s\n' 'aarch64_cortex-a53' ;;
	'list --installed')
		printf '%s\n' \
			'amneziawg-tools-2.0-r7 aarch64_cortex-a53 {fixture}' \
			'wireguard-tools-1.0-r1 aarch64_cortex-a53 {fixture}' \
			'kmod-tun-6.12.94-r1 aarch64_cortex-a53 {fixture}'
		;;
	'list --installed kmod-tun')
		printf '%s\n' 'kmod-tun-6.12.94-r1 aarch64_cortex-a53 {fixture}'
		;;
	'info --who-owns '*) printf '%s\n' 'fixture-owner-1-r1 owns the path' ;;
	*) exit 2 ;;
esac
EOF
cat > "$mockbin/df" <<'EOF'
#!/bin/sh
printf 'df %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
printf '%s\n' \
	'Filesystem           1024-blocks    Used Available Capacity Mounted on' \
	'/dev/loop0                65536   16384     49152      25% /overlay'
EOF
cat > "$mockbin/mount" <<'EOF'
#!/bin/sh
printf 'mount %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
printf '%s\n' '/dev/root on /rom type squashfs (ro)' \
	'overlayfs:/overlay on / type overlay (rw)'
EOF
cat > "$mockbin/uci" <<'EOF'
#!/bin/sh
printf 'uci %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
case "$*" in
	'-q show fstab')
		printf '%s\n' \
			"fstab.extroot.uuid='FIXTURE-UUID'" \
			"fstab.extroot.device='/dev/sda1'" \
			"fstab.extroot.target='/overlay'"
		;;
	'-q show network')
		printf '%s\n' \
			"network.awg3.proto='amneziawg3'" \
			"network.awg3.private_key='AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='" \
			"network.awg3.header_protection_key='CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC='" \
			"network.peer.endpoint_host='198.51.100.77'" \
			"network.wg.proto='wireguard'"
		;;
	*) exit 2 ;;
esac
EOF
cat > "$mockbin/free" <<'EOF'
#!/bin/sh
printf 'free %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
printf '%s\n' '              total        used        free' \
	'Mem:         524288      131072      393216'
EOF
cat > "$mockbin/ubus" <<'EOF'
#!/bin/sh
printf 'ubus %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
printf '%s\n' '{"interface":[{"interface":"lan","up":true,"private_key":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=","endpoint":"203.0.113.88"}]}'
EOF
cat > "$mockbin/ip" <<'EOF'
#!/bin/sh
printf 'ip %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
case "$*" in
	*'route show table all'*) printf '%s\n' 'default via 192.0.2.1 dev eth0' ;;
	'rule show') printf '%s\n' '0: from all lookup local' ;;
	*) printf '%s\n' 'awg2             UNKNOWN        10.0.0.2/32' ;;
esac
EOF
cat > "$mockbin/ps" <<'EOF'
#!/bin/sh
printf 'ps %s\n' "$*" >> "$PREFLIGHT_MOCK_LOG"
printf '%s\n' '1234 root /usr/bin/amneziawg-go -f awg2'
EOF
chmod 0755 "$mockbin"/*

sed \
	-e "s|^PATH=/usr/sbin:/usr/bin:/sbin:/bin$|PATH='${mockbin}:/usr/sbin:/usr/bin:/sbin:/bin'|" \
	-e "s|^PREFLIGHT_ROOT=$|PREFLIGHT_ROOT='${root}'|" \
	scripts/router-preflight.sh > "$rendered"
chmod 0755 "$rendered"

snapshot_root() {
	find "$root" -type f -print | LC_ALL=C sort |
		while IFS= read -r filename; do
			sha256sum "$filename"
		done
}

snapshot_root > "${TEST_TMP}/root.before"
: > "$mock_log"
PREFLIGHT_MOCK_LOG="$mock_log" "$rendered" > "$output"
snapshot_root > "${TEST_TMP}/root.after"
cmp "${TEST_TMP}/root.before" "${TEST_TMP}/root.after"

for expected in \
	"DISTRIB_RELEASE='25.12.5'" \
	'kernel_release=6.12.94' \
	'board_name=cudy,tr3000-v1' \
	'apk-tools 3.0.5' \
	'apk_architecture=aarch64_cortex-a53' \
	'kmod-tun-6.12.94-r1' \
	'default via 192.0.2.1 dev eth0' \
	'/usr/bin/amneziawg-go -f awg2' \
	'private_key=<redacted>' \
	'header_protection_key=<redacted>' \
	'endpoint_host=<redacted-endpoint>' \
	'uuid=<redacted-device>' \
	'Preflight is read-only.'; do
	grep -Fq "$expected" "$output"
done

for secret in \
	'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' \
	'CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC=' \
	'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=' \
	'198.51.100.77' \
	'203.0.113.88' \
	'FIXTURE-UUID' \
	'/dev/sda1'; do
	if grep -Fq "$secret" "$output"; then
		echo "Router preflight leaked fixture secret/state identifier: ${secret}" >&2
		exit 1
	fi
done

if rg -n '^(apk (add|del|update|upgrade)|uci (set|add|delete|commit)|ifup|ifdown|reboot|poweroff)( |$)' \
		"$mock_log" >/dev/null; then
	echo 'Router preflight invoked a mutating fixture command.' >&2
	exit 1
fi

echo 'Read-only router preflight tests passed.'
