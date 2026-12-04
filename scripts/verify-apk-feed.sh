#!/bin/sh
# shellcheck disable=SC3043
set -eu

APK_TOOL="${1:-}"
FEED_DIR="${2:-}"
REPORT_DIR="${3:-}"
SIGNING_STATUS="${4:-}"
PUBLIC_KEY="${5:-}"

[ -x "$APK_TOOL" ] || {
	echo "APK host tool was not found: $APK_TOOL" >&2
	exit 2
}
if [ ! -d "$FEED_DIR" ] || [ ! -f "${FEED_DIR}/packages.adb" ]; then
	echo "APK feed directory is incomplete: $FEED_DIR" >&2
	exit 2
fi
FEED_DIR="$(CDPATH='' cd -- "$FEED_DIR" && pwd)"
if [ -z "$REPORT_DIR" ] || [ -e "$REPORT_DIR" ]; then
	echo "APK report directory must not already exist: $REPORT_DIR" >&2
	exit 2
fi
case "$SIGNING_STATUS" in
	unsigned-test) [ -z "$PUBLIC_KEY" ] ;;
	signed-release) [ -s "$PUBLIC_KEY" ] ;;
	*)
		echo "Unknown feed signing status: $SIGNING_STATUS" >&2
	exit 2
		;;
esac

VERIFY_TMP="$(mktemp -d "${TMPDIR:-/tmp}/awg3-apk-verify.XXXXXX")"
trap 'case "$VERIFY_TMP" in "${TMPDIR:-/tmp}"/awg3-apk-verify.*) rm -rf -- "$VERIFY_TMP" ;; esac' EXIT
mkdir -p "$REPORT_DIR"

"$APK_TOOL" --allow-untrusted adbdump --format json \
	"${FEED_DIR}/packages.adb" > "${REPORT_DIR}/feed-index.json"
jq -e '.packages | type == "array" and length == 6' \
	"${REPORT_DIR}/feed-index.json" >/dev/null

EXPECTED_NAMES='amneziawg3
amneziawg3-go
amneziawg3-tools
amneziawg3-tools-aliases
luci-i18n-amneziawg3-ru
luci-proto-amneziawg3'
INDEX_NAMES="$(jq -r '.packages[].name' "${REPORT_DIR}/feed-index.json" |
	LC_ALL=C sort)"
[ "$INDEX_NAMES" = "$EXPECTED_NAMES" ] || {
	echo "APK index package names are incomplete or duplicated." >&2
	printf '%s\n' "$INDEX_NAMES" >&2
	exit 1
}

set -- "${FEED_DIR}"/*.apk
if [ "$#" -ne 6 ] || [ ! -f "$1" ]; then
	echo "Expected exactly six APK package files." >&2
	exit 1
fi

for package do
	package_file="$(basename "$package")"
	"$APK_TOOL" --allow-untrusted verify "$package" >/dev/null
	"$APK_TOOL" --allow-untrusted adbdump --format json "$package" \
		> "${VERIFY_TMP}/${package_file}.json"
done

jq -s 'sort_by(.info.name)' "${VERIFY_TMP}"/*.apk.json \
	> "${REPORT_DIR}/package-metadata.json"

validate_metadata() {
	local name="$1"
	local version="$2"
	local arch="$3"
	local license="$4"

	jq -e --arg name "$name" --arg version "$version" --arg arch "$arch" \
		--arg license "$license" '
			map(select(.info.name == $name)) | length == 1 and
			.[0].info.version == $version and
			.[0].info.arch == $arch and
			.[0].info.license == $license and
			(.[0].info.provides // []) == [($name + "-any")] and
			(.[0].info.replaces // []) == [] and
			(.[0].info.install_if // []) == [] and
			(.[0].info.maintainer | type == "string" and length > 0)
		' "${REPORT_DIR}/package-metadata.json" >/dev/null || {
		echo "Unexpected metadata for $name." >&2
		jq -c --arg name "$name" '
			map(select(.info.name == $name))[0].info |
			{name, version, arch, license, maintainer}
		' "${REPORT_DIR}/package-metadata.json" >&2 || true
		exit 1
	}
}

validate_metadata amneziawg3 3.1.20260814-r2 noarch MIT
validate_metadata amneziawg3-go 3.1.20261116-r3 aarch64_cortex-a53 MIT
validate_metadata amneziawg3-tools 3.1.20260812-r3 aarch64_cortex-a53 \
	'GPL-2.0-only AND Apache-2.0'
validate_metadata amneziawg3-tools-aliases 3.1.20260812-r3 noarch MIT
validate_metadata luci-i18n-amneziawg3-ru 3.1.20260814-r2 noarch Apache-2.0
validate_metadata luci-proto-amneziawg3 3.1.20260814-r2 noarch Apache-2.0

jq '[.[] | {
	name: .info.name,
	version: .info.version,
	arch: .info.arch,
	depends: ((.info.depends // []) | sort),
	provides: ((.info.provides // []) | sort),
	replaces: ((.info.replaces // []) | sort),
	install_if: ((.info.install_if // []) | sort)
}] | sort_by(.name)' "${REPORT_DIR}/package-metadata.json" \
	> "${REPORT_DIR}/package-identity.json"

require_dependency() {
	local package="$1"
	local dependency="$2"

	jq -e --arg package "$package" --arg dependency "$dependency" '
		(map(select(.info.name == $package))[0].info.depends // []) as $depends |
		($depends | type == "array") and
		($depends | index($dependency) != null)
	' "${REPORT_DIR}/package-metadata.json" >/dev/null || {
		echo "$package does not depend on $dependency." >&2
		jq -c --arg package "$package" '
			map(select(.info.name == $package))[0].info |
			{name, depends}
		' "${REPORT_DIR}/package-metadata.json" >&2 || true
		exit 1
	}
}

require_dependency amneziawg3 amneziawg3-go
require_dependency amneziawg3 amneziawg3-tools
require_dependency amneziawg3 luci-i18n-amneziawg3-ru
require_dependency amneziawg3 luci-proto-amneziawg3
require_dependency amneziawg3-tools amneziawg3-go
require_dependency amneziawg3-tools-aliases amneziawg3-tools
require_dependency luci-i18n-amneziawg3-ru luci-proto-amneziawg3
require_dependency luci-proto-amneziawg3 amneziawg3-tools
require_dependency amneziawg3-go '!amneziawg-go'
require_dependency amneziawg3-tools '!amneziawg-tools'
require_dependency amneziawg3-tools-aliases '!amneziawg-tools'

jq '[.[] |
	select(.info.name == "amneziawg3-go" or
		.info.name == "amneziawg3-tools" or
		.info.name == "amneziawg3-tools-aliases") |
	{
		name: .info.name,
		version: .info.version,
		arch: .info.arch,
		negative_dependencies: [
			(.info.depends // [])[] | select(startswith("!"))
		]
	}]' "${REPORT_DIR}/package-metadata.json" \
	> "${REPORT_DIR}/negative-dependencies.json"
jq -e '
	(length == 3) and
	((map(select(.name == "amneziawg3-go" and
		.negative_dependencies == ["!amneziawg-go"])) | length) == 1) and
	((map(select(.name == "amneziawg3-tools" and
		.negative_dependencies == ["!amneziawg-tools"])) | length) == 1) and
	((map(select(.name == "amneziawg3-tools-aliases" and
		.negative_dependencies == ["!amneziawg-tools"])) | length) == 1)
' "${REPORT_DIR}/negative-dependencies.json" >/dev/null

jq -r '.[] | .info.name as $package | .paths[]? |
	.name as $directory | .files[]? |
	[$package, (("/" + $directory + "/" + .name) | gsub("/+"; "/"))] |
	@tsv' "${REPORT_DIR}/package-metadata.json" |
	LC_ALL=C sort > "${REPORT_DIR}/installed-files.txt"

assert_package_files() {
	local package="$1"
	local expected="$2"
	local actual_file="${VERIFY_TMP}/${package}.files"
	local expected_file="${VERIFY_TMP}/${package}.expected"

	awk -F '\t' -v package="$package" '$1 == package { print $2 }' \
		"${REPORT_DIR}/installed-files.txt" | LC_ALL=C sort > "$actual_file"
	printf '%s\n' "$expected" | sed '/^$/d' | LC_ALL=C sort > "$expected_file"
	diff -u "$expected_file" "$actual_file" || {
		echo "Unexpected installed file list for $package." >&2
		exit 1
	}
}

assert_package_files amneziawg3 '/lib/apk/packages/amneziawg3.list'
assert_package_files amneziawg3-go '/lib/apk/packages/amneziawg3-go.list
/usr/bin/amneziawg-go
/usr/libexec/amneziawg3/amneziawg3.init'
assert_package_files amneziawg3-tools '/lib/apk/packages/amneziawg3-tools.conffiles
/lib/apk/packages/amneziawg3-tools.list
/lib/netifd/proto/amneziawg3.sh
/lib/upgrade/keep.d/amneziawg3-tools
/usr/bin/amneziawg3_watchdog
/usr/bin/awg-quick3
/usr/bin/awg3
/usr/libexec/amneziawg3/amneziawg3-key-helper
/usr/libexec/amneziawg3/awg
/usr/libexec/amneziawg3/awg-quick'
assert_package_files amneziawg3-tools-aliases '/lib/apk/packages/amneziawg3-tools-aliases.list
/usr/bin/awg
/usr/bin/awg-quick'
assert_package_files luci-i18n-amneziawg3-ru '/etc/uci-defaults/luci-i18n-amneziawg3-ru
/lib/apk/packages/luci-i18n-amneziawg3-ru.list
/usr/lib/lua/luci/i18n/amneziawg3.ru.lmo'
assert_package_files luci-proto-amneziawg3 '/lib/apk/packages/luci-proto-amneziawg3.list
/usr/share/rpcd/acl.d/luci-amneziawg3.json
/usr/share/rpcd/ucode/luci.amneziawg3
/www/luci-static/resources/protocol/amneziawg3.js'

if awk -F '\t' '$1 != "amneziawg3-tools-aliases" &&
	($2 == "/usr/bin/awg" || $2 == "/usr/bin/awg-quick") { found = 1 }
	END { exit !found }' "${REPORT_DIR}/installed-files.txt"; then
	echo "A non-alias package owns a standard AWG command path." >&2
	exit 1
fi

if [ "$SIGNING_STATUS" = signed-release ]; then
	KEYS_DIR="${VERIFY_TMP}/keys"
	mkdir -p "$KEYS_DIR"
	cp "$PUBLIC_KEY" "${KEYS_DIR}/awg-openwrt3.pem"
	"$APK_TOOL" --keys-dir "$KEYS_DIR" verify \
		"${FEED_DIR}/packages.adb" >/dev/null
else
	"$APK_TOOL" --allow-untrusted verify \
		"${FEED_DIR}/packages.adb" >/dev/null
fi

cat > "${VERIFY_TMP}/repositories.list" <<EOF
ndx file://${FEED_DIR}/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/targets/mediatek/filogic/packages/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/targets/mediatek/filogic/kmods/6.12.112-1-f0a7348f9cb959e1bf4d0447669b031e/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/packages/aarch64_cortex-a53/base/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/packages/aarch64_cortex-a53/luci/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/packages/aarch64_cortex-a53/packages/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/packages/aarch64_cortex-a53/routing/packages.adb
ndx https://downloads.openwrt.org/releases/25.12.6/packages/aarch64_cortex-a53/telephony/packages.adb
EOF
mkdir -p "${VERIFY_TMP}/root"
set -- add --initdb
[ "$(id -u)" -eq 0 ] || set -- "$@" --usermode
"$APK_TOOL" --root "${VERIFY_TMP}/root" \
	--arch aarch64_cortex-a53 \
	--repositories-file /dev/null \
	--allow-untrusted --cache=no \
	"$@" >/dev/null
"$APK_TOOL" --root "${VERIFY_TMP}/root" \
	--arch aarch64_cortex-a53 \
	--repositories-file "${VERIFY_TMP}/repositories.list" \
	--allow-untrusted --cache=no --simulate \
	add amneziawg3 amneziawg3-tools-aliases \
		luci-i18n-amneziawg3-ru \
	> "${REPORT_DIR}/solver-plan.txt"

for package in amneziawg3 amneziawg3-go amneziawg3-tools \
	amneziawg3-tools-aliases luci-i18n-amneziawg3-ru \
	luci-proto-amneziawg3; do
	grep -Fq "$package" "${REPORT_DIR}/solver-plan.txt" || {
		echo "APK solver did not select $package." >&2
		exit 1
	}
done

"$(dirname "$0")/test-apk-lifecycle.sh" \
	"$APK_TOOL" \
	"$FEED_DIR" \
	"$REPORT_DIR" \
	"${REPORT_DIR}/package-metadata.json" \
	"${VERIFY_TMP}/repositories.list"

cat > "${REPORT_DIR}/verification-summary.txt" <<EOF
Package-Count: 6
Feed-Signing: ${SIGNING_STATUS}
Index-Readable: yes
Package-Integrity: verified
Metadata-Allowlist: verified
Package-Identity-Provides: verified
No-Replaces-Or-Install-If: verified
Installed-File-Allowlist: verified
Dependency-Solver: verified
Negative-Dependency-Metadata: verified
Forward-AWG2-Conflict: verified
Partial-Transaction-Rejection: verified
Reverse-AWG2-Conflict: verified
Reverse-Aliases-Collision: verified
Upgrade-r2-to-r3: verified
Repeated-r3-Add-Upgrade: verified
Authoritative-Lifecycle-State: verified
Housekeeping-Allowlist: verified
EOF

echo "APK metadata, files, index, and solver checks passed."
