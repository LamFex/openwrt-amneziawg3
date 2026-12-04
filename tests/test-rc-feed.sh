#!/usr/bin/env bash
set -euo pipefail

REPOSITORY_ROOT="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
TEST_TMP="$(mktemp -d "${TMPDIR:-/tmp}/awg3-rc-feed.XXXXXX")"
trap 'case "$TEST_TMP" in "${TMPDIR:-/tmp}"/awg3-rc-feed.*) rm -rf -- "$TEST_TMP" ;; esac' EXIT

cd "$REPOSITORY_ROOT"
for command_name in jq openssl sha256sum; do
	command -v "$command_name" >/dev/null 2>&1 || {
		echo "${command_name} is required for RC feed fixture tests." >&2
		exit 1
	}
done

dist="${TEST_TMP}/signed-dist"
output="${TEST_TMP}/staged"
mkdir -p "$dist"
source_revision="$(git rev-parse HEAD)"

expected_apks=(
	amneziawg3-3.1.20260814-r2.apk
	amneziawg3-go-3.1.20261116-r3.apk
	amneziawg3-tools-3.1.20260812-r3.apk
	amneziawg3-tools-aliases-3.1.20260812-r3.apk
	luci-i18n-amneziawg3-ru-3.1.20260814-r2.apk
	luci-proto-amneziawg3-3.1.20260814-r2.apk
)
for filename in "${expected_apks[@]}"; do
	printf 'signed fixture payload: %s\n' "$filename" > "${dist}/${filename}"
done
printf '%s\n' 'signed fixture index' > "${dist}/packages.adb"

# The pipe creates only a disposable public fixture key. No private key is
# persisted, logged, copied to the staged feed, or usable as a release key.
openssl ecparam -name prime256v1 -genkey -noout 2>/dev/null |
	openssl ec -pubout -out "${dist}/awg-openwrt3.pem" 2>/dev/null

cat > "${dist}/build-info.txt" <<EOF
OpenWrt-Version: 25.12.6
OpenWrt-Target: mediatek/filogic
OpenWrt-Architecture: aarch64_cortex-a53
SDK-SHA256: 1c04ac47bdfc361d6aab299eb520d570e368013dedcb8d29cf39dc7168ae642e
Feed-Signing: signed-release
Artifact-Class: signed-release-build
Acceptance-Status: verified
Source-Revision: ${source_revision}
EOF
cat > "${dist}/ci-artifact-status.txt" <<'EOF'
Artifact-Class: signed-release-build
Acceptance-Status: verified
Verification-Exit-Code: 0
Publication-Performed-By-Build-Script: no
Private-Signing-Material-Included: no
EOF
cat > "${dist}/verification-summary.txt" <<'EOF'
Package-Count: 6
Package-Integrity: verified
Negative-Dependency-Metadata: verified
Forward-AWG2-Conflict: verified
Partial-Transaction-Rejection: verified
Reverse-AWG2-Conflict: verified
Upgrade-r2-to-r3: verified
Repeated-r3-Add-Upgrade: verified
EOF
cat > "${dist}/package-identity.json" <<'EOF'
[
  {"name":"amneziawg3","version":"3.1.20260814-r2","arch":"noarch","provides":["amneziawg3-any"],"depends":["amneziawg3-go","amneziawg3-tools","libc","luci-i18n-amneziawg3-ru","luci-proto-amneziawg3"],"replaces":[],"install_if":[]},
  {"name":"amneziawg3-go","version":"3.1.20261116-r3","arch":"aarch64_cortex-a53","provides":["amneziawg3-go-any"],"depends":["!amneziawg-go","kmod-tun","libc"],"replaces":[],"install_if":[]},
  {"name":"amneziawg3-tools","version":"3.1.20260812-r3","arch":"aarch64_cortex-a53","provides":["amneziawg3-tools-any"],"depends":["!amneziawg-tools","amneziawg3-go","bash","ip-full","libc","netifd","nftables-json","resolveip"],"replaces":[],"install_if":[]},
  {"name":"amneziawg3-tools-aliases","version":"3.1.20260812-r3","arch":"noarch","provides":["amneziawg3-tools-aliases-any"],"depends":["!amneziawg-tools","amneziawg3-tools","libc"],"replaces":[],"install_if":[]},
  {"name":"luci-i18n-amneziawg3-ru","version":"3.1.20260814-r2","arch":"noarch","provides":["luci-i18n-amneziawg3-ru-any"],"depends":["libc","luci-proto-amneziawg3"],"replaces":[],"install_if":[]},
  {"name":"luci-proto-amneziawg3","version":"3.1.20260814-r2","arch":"noarch","provides":["luci-proto-amneziawg3-any"],"depends":["amneziawg3-tools","libc","ucode"],"replaces":[],"install_if":[]}
]
EOF
cat > "${dist}/negative-dependencies.json" <<'EOF'
[
  {"name":"amneziawg3-go","version":"3.1.20261116-r3","arch":"aarch64_cortex-a53","negative_dependencies":["!amneziawg-go"]},
  {"name":"amneziawg3-tools","version":"3.1.20260812-r3","arch":"aarch64_cortex-a53","negative_dependencies":["!amneziawg-tools"]},
  {"name":"amneziawg3-tools-aliases","version":"3.1.20260812-r3","arch":"noarch","negative_dependencies":["!amneziawg-tools"]}
]
EOF
for filename in feed-index.json package-metadata.json; do
	printf '%s\n' '{}' > "${dist}/${filename}"
done
for filename in installed-files.txt solver-plan.txt apk-lifecycle-report.txt \
	verification-run.log; do
	printf 'verified fixture evidence: %s\n' "$filename" > "${dist}/${filename}"
done

write_build_checksums() {
	(
		cd "$dist"
		find . -type f ! -name 'SHA256SUMS*' -print | LC_ALL=C sort |
			while IFS= read -r filename; do
				sha256sum "$filename"
			done > SHA256SUMS.tmp
		mv SHA256SUMS.tmp SHA256SUMS
	)
}

write_build_checksums
./scripts/prepare-rc-feed.sh "$dist" "$output" \
	'https://example.invalid/openwrt-amneziawg3/feed' \
	> "${TEST_TMP}/prepare.output"

[[ -s "${output}/feed/aarch64_cortex-a53/packages.adb" ]]
[[ -s "${output}/feed/awg-openwrt3.pem" ]]
[[ -x "${output}/install.sh" ]]
[[ -s "${output}/RC-PROVENANCE.txt" ]]
[[ -s "${output}/evidence/package-identity.json" ]]
grep -Fq 'Candidate-Class: signed-release-candidate' \
	"${output}/RC-PROVENANCE.txt"
grep -Fq 'Publication-Status: local-only' "${output}/RC-PROVENANCE.txt"
grep -Fq 'https://example.invalid/openwrt-amneziawg3/feed' \
	"${output}/install.sh"
if rg -n '@FEED_BASE_URL@|@PUBLIC_KEY_SHA256@' "${output}/install.sh" >/dev/null; then
	echo 'Rendered RC installer retains a template placeholder.' >&2
	exit 1
fi
if find "$output" -type f \( -iname '*private*.pem' -o \
	-iname 'private-key.pem' -o -iname '*.key' \) -print -quit | grep -q .; then
	echo 'Private key-like material entered the staged RC feed fixture.' >&2
	exit 1
fi
(
	cd "$output"
	sha256sum -c SHA256SUMS >/dev/null
)

# An unsigned status must be rejected even when its checksums are internally
# consistent, and a post-checksum payload change must also fail closed.
cp "${dist}/build-info.txt" "${TEST_TMP}/build-info.signed"
sed -e 's/Feed-Signing: signed-release/Feed-Signing: unsigned-test/' \
	-e 's/Artifact-Class: signed-release-build/Artifact-Class: ci-only/' \
	-e 's/Acceptance-Status: verified/Acceptance-Status: verified-ci-only/' \
	"${TEST_TMP}/build-info.signed" > "${dist}/build-info.txt"
write_build_checksums
if ./scripts/prepare-rc-feed.sh "$dist" "${TEST_TMP}/unsigned-output" \
	'https://example.invalid/openwrt-amneziawg3/feed' \
	> "${TEST_TMP}/unsigned.output" 2>&1; then
	echo 'Unsigned build unexpectedly entered the RC feed.' >&2
	exit 1
fi

cp "${TEST_TMP}/build-info.signed" "${dist}/build-info.txt"
write_build_checksums
printf '%s\n' 'tamper' >> "${dist}/${expected_apks[0]}"
if ./scripts/prepare-rc-feed.sh "$dist" "${TEST_TMP}/tampered-output" \
	'https://example.invalid/openwrt-amneziawg3/feed' \
	> "${TEST_TMP}/tampered.output" 2>&1; then
	echo 'Tampered build unexpectedly entered the RC feed.' >&2
	exit 1
fi

echo 'RC feed staging tests passed.'
