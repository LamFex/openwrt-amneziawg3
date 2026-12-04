#!/bin/sh
# shellcheck disable=SC2009
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
# Constant live root. Fixture tests rewrite only their private copy.
PREFLIGHT_ROOT=

section() {
	printf '\n== %s ==\n' "$1"
}

redact_uci() {
	sed -E \
		-e "s/(private_key|preshared_key|header_protection_key)='[^']*'/\1='<redacted>'/g" \
		-e 's/(private_key|preshared_key|header_protection_key)=[^ ]{1,}/\1=<redacted>/g' \
		-e "s/(endpoint_host|endpoint)='[^']*'/\1='<redacted-endpoint>'/g" \
		-e 's/(endpoint_host|endpoint)=[^ ]{1,}/\1=<redacted-endpoint>/g'
}

redact_fstab() {
	sed -E \
		-e "s/(\.uuid|\.device)='[^']*'/\1='<redacted-device>'/g" \
		-e 's/(\.uuid|\.device)=[^ ]{1,}/\1=<redacted-device>/g'
}

redact_json() {
	sed -E \
		-e 's/("(private_key|preshared_key|header_protection_key)"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"<redacted>"/g' \
		-e 's/("(endpoint|endpoint_host)"[[:space:]]*:[[:space:]]*)"[^"]*"/\1"<redacted-endpoint>"/g'
}

section "OpenWrt release and kernel"
cat "${PREFLIGHT_ROOT}/etc/openwrt_release" 2>/dev/null || true
printf 'kernel_release=%s\n' "$(uname -r 2>/dev/null || printf unknown)"
printf 'kernel_machine=%s\n' "$(uname -m 2>/dev/null || printf unknown)"

section "Device"
printf 'model='
cat "${PREFLIGHT_ROOT}/tmp/sysinfo/model" 2>/dev/null || true
printf 'board_name='
cat "${PREFLIGHT_ROOT}/tmp/sysinfo/board_name" 2>/dev/null || true

section "APK package manager"
apk --version 2>/dev/null || true
printf 'apk_architecture='
apk --print-arch 2>/dev/null || true

section "Storage and free overlay space"
df -h / /overlay 2>/dev/null || df -h / 2>/dev/null || true
df -Pk /overlay 2>/dev/null || df -Pk / 2>/dev/null || true

section "Mount and extroot state"
mount 2>/dev/null |
	grep -E ' on /($| )| on /(overlay|rom)( |$)' || true
uci -q show fstab 2>/dev/null | redact_fstab || true

section "RAM"
free -h 2>/dev/null || free 2>/dev/null ||
	sed -n '1,8p' "${PREFLIGHT_ROOT}/proc/meminfo" 2>/dev/null || true

section "Installed AmneziaWG packages"
apk list --installed 2>/dev/null |
	grep -E '(^| )(amnezia|awg)' || true

section "Installed WireGuard packages"
apk list --installed 2>/dev/null |
	grep -E '(^| )(wireguard|luci-proto-wireguard|kmod-wireguard)' || true

section "kmod-tun prerequisite"
apk list --installed kmod-tun 2>/dev/null || true

section "netifd state"
"${PREFLIGHT_ROOT}/etc/init.d/network" status 2>/dev/null || true
ubus call network.interface dump 2>/dev/null | redact_json || true

section "Network interfaces"
ip -brief link show 2>/dev/null || ip link show 2>/dev/null || true
ip -brief address show 2>/dev/null || ip address show 2>/dev/null || true

section "Current rules and routes"
ip rule show 2>/dev/null || true
ip -4 route show table all 2>/dev/null || true
ip -6 route show table all 2>/dev/null || true

section "Relevant UCI interfaces with secrets redacted"
uci -q show network 2>/dev/null |
	grep -E '(^network\..*proto=|amnezia|wireguard|private_key|preshared_key|header_protection_key|endpoint_host|endpoint)' |
	redact_uci || true

section "Current AWG and WireGuard processes"
ps w 2>/dev/null |
	grep -E '[a]mneziawg|[w]ireguard|[a]wg' || true

section "Current AWG runtime sockets"
if [ -d "${PREFLIGHT_ROOT}/var/run/amneziawg" ]; then
	find "${PREFLIGHT_ROOT}/var/run/amneziawg" -maxdepth 1 -type s \
		-exec ls -ld {} \; \
		2>/dev/null || true
fi

section "Existing command ownership"
for path in \
	"${PREFLIGHT_ROOT}/usr/bin/amneziawg-go" \
	"${PREFLIGHT_ROOT}/usr/bin/awg" \
	"${PREFLIGHT_ROOT}/usr/bin/awg-quick" \
	"${PREFLIGHT_ROOT}/usr/bin/awg3" \
	"${PREFLIGHT_ROOT}/usr/bin/awg-quick3"; do
	if [ -e "$path" ] || [ -L "$path" ]; then
		ls -ld "$path"
		apk info --who-owns "$path" 2>/dev/null || true
	fi
done

printf '\nPreflight is read-only. No package, UCI, service, route, firewall, or network state was changed.\n'
