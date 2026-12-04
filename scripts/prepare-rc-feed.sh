#!/bin/sh
set -eu
umask 022
PATH=/usr/sbin:/usr/bin:/sbin:/bin

usage() {
	echo "Usage: $0 <verified-signed-dist> <new-output-directory> <https-feed-base-url>" >&2
	exit 2
}

fail() {
	echo "prepare-rc-feed: $*" >&2
	exit 1
}

[ "$#" -eq 3 ] || usage
SOURCE_DIR="$1"
OUTPUT_REQUEST="$2"
FEED_BASE_URL="$3"
FINAL_OUTPUT_DIR=
STAGING_DIR=

cleanup() {
	[ -n "$STAGING_DIR" ] || return 0
	case "$STAGING_DIR" in
		"${FINAL_OUTPUT_DIR}.staging."*) rm -rf -- "$STAGING_DIR" ;;
	esac
}

trap cleanup EXIT HUP INT TERM

for command_name in awk basename chmod cp dirname find git grep jq mkdir \
	mktemp mv openssl rm sed sha256sum sort; do
	command -v "$command_name" >/dev/null 2>&1 ||
		fail "required command was not found: ${command_name}"
done

[ -d "$SOURCE_DIR" ] || fail "signed build directory was not found: ${SOURCE_DIR}"
SOURCE_DIR="$(CDPATH='' cd -- "$SOURCE_DIR" && pwd)"

case "$FEED_BASE_URL" in
	https://*) ;;
	*) fail "feed base URL must use https://" ;;
esac
case "$FEED_BASE_URL" in
	*'@'*|*'|'*|*' '*|*"	"*|*"
"*) fail "feed base URL contains an unsafe template character" ;;
esac
case "$FEED_BASE_URL" in
	*/) fail "feed base URL must not end with a slash" ;;
esac

OUTPUT_PARENT="$(dirname -- "$OUTPUT_REQUEST")"
OUTPUT_NAME="$(basename -- "$OUTPUT_REQUEST")"
case "$OUTPUT_NAME" in
	''|.|..) fail "output directory name is invalid: ${OUTPUT_REQUEST}" ;;
esac
[ -d "$OUTPUT_PARENT" ] ||
	fail "output parent directory does not exist: ${OUTPUT_PARENT}"
OUTPUT_PARENT="$(CDPATH='' cd -- "$OUTPUT_PARENT" && pwd)"
FINAL_OUTPUT_DIR="${OUTPUT_PARENT}/${OUTPUT_NAME}"
if [ -e "$FINAL_OUTPUT_DIR" ] || [ -L "$FINAL_OUTPUT_DIR" ]; then
	fail "output directory must not already exist: ${FINAL_OUTPUT_DIR}"
fi

expected_apks='amneziawg3-3.1.20260814-r2.apk
amneziawg3-go-3.1.20261116-r4.apk
amneziawg3-tools-3.1.20260812-r3.apk
amneziawg3-tools-aliases-3.1.20260812-r3.apk
luci-i18n-amneziawg3-ru-3.1.20260814-r3.apk
luci-proto-amneziawg3-3.1.20260814-r3.apk'

actual_apks="$(find "$SOURCE_DIR" -mindepth 1 -maxdepth 1 -type f \
	-name '*.apk' -exec basename {} \; | LC_ALL=C sort)"
[ "$actual_apks" = "$expected_apks" ] ||
	fail "signed build does not contain the exact six RC APK filenames"

required_evidence='packages.adb
SHA256SUMS
build-info.txt
ci-artifact-status.txt
feed-index.json
package-metadata.json
package-identity.json
negative-dependencies.json
installed-files.txt
solver-plan.txt
apk-lifecycle-report.txt
verification-summary.txt
verification-run.log
awg-openwrt3.pem'
printf '%s\n' "$required_evidence" | while IFS= read -r filename; do
	[ -s "${SOURCE_DIR}/${filename}" ] ||
		fail "required signed-build evidence is missing or empty: ${filename}"
done

if find "$SOURCE_DIR" -mindepth 1 -maxdepth 1 -type f \
	\( -iname '*private*.pem' -o -iname 'private-key.pem' -o \
	-iname '*.key' -o -iname '*.p12' -o -iname '*.pfx' \) \
	-print -quit | grep -q .; then
	fail "private signing material is present in the source artifact"
fi

(
	cd "$SOURCE_DIR"
	sha256sum -c SHA256SUMS >/dev/null
) || fail "signed-build SHA256SUMS verification failed"

for expected in \
	'OpenWrt-Version: 25.12.6' \
	'OpenWrt-Target: mediatek/filogic' \
	'OpenWrt-Architecture: aarch64_cortex-a53' \
	'SDK-SHA256: 1c04ac47bdfc361d6aab299eb520d570e368013dedcb8d29cf39dc7168ae642e' \
	'Feed-Signing: signed-release' \
	'Artifact-Class: signed-release-build' \
	'Acceptance-Status: verified'; do
	grep -Fqx "$expected" "${SOURCE_DIR}/build-info.txt" ||
		fail "build provenance mismatch: ${expected}"
done
for expected in \
	'Artifact-Class: signed-release-build' \
	'Acceptance-Status: verified' \
	'Verification-Exit-Code: 0' \
	'Publication-Performed-By-Build-Script: no' \
	'Private-Signing-Material-Included: no'; do
	grep -Fqx "$expected" "${SOURCE_DIR}/ci-artifact-status.txt" ||
		fail "signed-build status mismatch: ${expected}"
done

SOURCE_REVISION="$(sed -n 's/^Source-Revision: //p' \
	"${SOURCE_DIR}/build-info.txt")"
case "$SOURCE_REVISION" in
	????????????????????????????????????????) ;;
	*) fail "source revision is not a full 40-character commit SHA" ;;
esac
case "$SOURCE_REVISION" in
	*[!0-9a-f]*) fail "source revision is not a lowercase hexadecimal SHA" ;;
esac
REPOSITORY_ROOT="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
if git -C "$REPOSITORY_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
	CURRENT_REVISION="$(git -C "$REPOSITORY_ROOT" rev-parse HEAD)"
	[ "$SOURCE_REVISION" = "$CURRENT_REVISION" ] ||
		fail "signed build revision ${SOURCE_REVISION} does not match HEAD ${CURRENT_REVISION}"
fi

jq -e '
	length == 6 and
	([.[].name] | sort) ==
		(["amneziawg3", "amneziawg3-go", "amneziawg3-tools",
		  "amneziawg3-tools-aliases", "luci-i18n-amneziawg3-ru",
		  "luci-proto-amneziawg3"] | sort) and
	all(.[]; .provides == [(.name + "-any")] and
		.replaces == [] and .install_if == []) and
	(map(select(.name == "amneziawg3"))[0] |
		.version == "3.1.20260814-r2" and .arch == "noarch" and
		.depends == ["amneziawg3-go", "amneziawg3-tools", "libc",
			"luci-i18n-amneziawg3-ru", "luci-proto-amneziawg3"]) and
	(map(select(.name == "amneziawg3-go"))[0] |
		.version == "3.1.20261116-r4" and
		.arch == "aarch64_cortex-a53" and
		.depends == ["!amneziawg-go", "kmod-tun", "libc"]) and
	(map(select(.name == "amneziawg3-tools"))[0] |
		.version == "3.1.20260812-r3" and
		.arch == "aarch64_cortex-a53" and
		.depends == ["!amneziawg-tools", "amneziawg3-go", "bash",
			"ip-full", "libc", "netifd", "nftables-json", "resolveip"]) and
	(map(select(.name == "amneziawg3-tools-aliases"))[0] |
		.version == "3.1.20260812-r3" and .arch == "noarch" and
		.depends == ["!amneziawg-tools", "amneziawg3-tools", "libc"]) and
	(map(select(.name == "luci-i18n-amneziawg3-ru"))[0] |
		.version == "3.1.20260814-r3" and .arch == "noarch" and
		.depends == ["libc", "luci-proto-amneziawg3"]) and
	(map(select(.name == "luci-proto-amneziawg3"))[0] |
		.version == "3.1.20260814-r3" and .arch == "noarch" and
		.depends == ["amneziawg3-tools", "libc", "ucode"])
' "${SOURCE_DIR}/package-identity.json" >/dev/null ||
	fail "package identity or conflict metadata is not release-eligible"

jq -e '
	. == [
		{"name":"amneziawg3-go","version":"3.1.20261116-r4",
		 "arch":"aarch64_cortex-a53",
		 "negative_dependencies":["!amneziawg-go"]},
		{"name":"amneziawg3-tools","version":"3.1.20260812-r3",
		 "arch":"aarch64_cortex-a53",
		 "negative_dependencies":["!amneziawg-tools"]},
		{"name":"amneziawg3-tools-aliases","version":"3.1.20260812-r3",
		 "arch":"noarch","negative_dependencies":["!amneziawg-tools"]}
	]
' "${SOURCE_DIR}/negative-dependencies.json" >/dev/null ||
	fail "negative dependency report does not match the RC policy"

for expected in \
	'Package-Count: 6' \
	'Package-Integrity: verified' \
	'Negative-Dependency-Metadata: verified' \
	'Forward-AWG2-Conflict: verified' \
	'Partial-Transaction-Rejection: verified' \
	'Reverse-AWG2-Conflict: verified' \
	'Upgrade-r2-to-r3: verified' \
	'Repeated-r3-Add-Upgrade: verified'; do
	grep -Fqx "$expected" "${SOURCE_DIR}/verification-summary.txt" ||
		fail "acceptance summary mismatch: ${expected}"
done

PUBLIC_KEY="${SOURCE_DIR}/awg-openwrt3.pem"
openssl pkey -pubin -in "$PUBLIC_KEY" -noout 2>/dev/null ||
	fail "public signing key is not a valid PEM public key"
PUBLIC_KEY_TEXT="$(openssl pkey -pubin -in "$PUBLIC_KEY" -text -noout 2>/dev/null)"
printf '%s\n' "$PUBLIC_KEY_TEXT" |
	grep -Eq 'ASN1 OID: prime256v1|NIST CURVE: P-256' ||
	fail "public signing key is not EC P-256"
PUBLIC_KEY_FILE_SHA256="$(sha256sum "$PUBLIC_KEY" | awk '{ print $1 }')"
PUBLIC_KEY_SPKI_SHA256="$(openssl pkey -pubin -in "$PUBLIC_KEY" \
	-outform DER 2>/dev/null | sha256sum | awk '{ print $1 }')"

STAGING_DIR="$(mktemp -d "${FINAL_OUTPUT_DIR}.staging.XXXXXX")" ||
	fail "could not create private RC staging directory"
chmod 0700 "$STAGING_DIR"
OUTPUT_DIR="$STAGING_DIR"
mkdir -p "${OUTPUT_DIR}/feed/aarch64_cortex-a53" \
	"${OUTPUT_DIR}/evidence"
printf '%s\n' "$expected_apks" | while IFS= read -r filename; do
	cp "${SOURCE_DIR}/${filename}" \
		"${OUTPUT_DIR}/feed/aarch64_cortex-a53/${filename}"
done
cp "${SOURCE_DIR}/packages.adb" \
	"${OUTPUT_DIR}/feed/aarch64_cortex-a53/packages.adb"
cp "$PUBLIC_KEY" "${OUTPUT_DIR}/feed/awg-openwrt3.pem"

for filename in build-info.txt ci-artifact-status.txt feed-index.json \
	package-metadata.json package-identity.json negative-dependencies.json \
	installed-files.txt solver-plan.txt apk-lifecycle-report.txt \
	verification-summary.txt verification-run.log; do
	cp "${SOURCE_DIR}/${filename}" "${OUTPUT_DIR}/evidence/${filename}"
done
cp "${SOURCE_DIR}/SHA256SUMS" \
	"${OUTPUT_DIR}/evidence/build-SHA256SUMS"

sed \
	-e "s|@FEED_BASE_URL@|${FEED_BASE_URL}|g" \
	-e "s|@PUBLIC_KEY_SHA256@|${PUBLIC_KEY_FILE_SHA256}|g" \
	"${REPOSITORY_ROOT}/scripts/install.sh.in" > "${OUTPUT_DIR}/install.sh"
chmod 0755 "${OUTPUT_DIR}/install.sh"

cat > "${OUTPUT_DIR}/RC-PROVENANCE.txt" <<EOF
Candidate-Class: signed-release-candidate
Publication-Status: local-only
Source-Revision: ${SOURCE_REVISION}
OpenWrt-Version: 25.12.6
OpenWrt-Target: mediatek/filogic
OpenWrt-Architecture: aarch64_cortex-a53
SDK-SHA256: 1c04ac47bdfc361d6aab299eb520d570e368013dedcb8d29cf39dc7168ae642e
Feed-Signing: signed-release
Public-Key-Filename: awg-openwrt3.pem
Public-Key-File-SHA256: ${PUBLIC_KEY_FILE_SHA256}
Public-Key-SPKI-SHA256: ${PUBLIC_KEY_SPKI_SHA256}
Publication-Performed-By-Preparation-Script: no
EOF

(
	cd "$OUTPUT_DIR"
	find . -type f ! -name 'SHA256SUMS*' -print | LC_ALL=C sort |
		while IFS= read -r filename; do
			sha256sum "$filename"
		done > SHA256SUMS.tmp
	mv SHA256SUMS.tmp SHA256SUMS
	sha256sum -c SHA256SUMS >/dev/null
)

if find "$OUTPUT_DIR" -type f \
	\( -iname '*private*.pem' -o -iname 'private-key.pem' -o \
	-iname '*.key' -o -iname '*.p12' -o -iname '*.pfx' \) \
	-print -quit | grep -q .; then
	fail "private signing material entered the staged RC feed"
fi

mv "$STAGING_DIR" "$FINAL_OUTPUT_DIR"
STAGING_DIR=
trap - EXIT HUP INT TERM

printf 'RC feed staged locally: %s\n' "$FINAL_OUTPUT_DIR"
printf 'Source revision: %s\n' "$SOURCE_REVISION"
printf 'Public key file SHA-256: %s\n' "$PUBLIC_KEY_FILE_SHA256"
printf 'Public key SPKI SHA-256: %s\n' "$PUBLIC_KEY_SPKI_SHA256"
printf '%s\n' 'No publication was performed.'
