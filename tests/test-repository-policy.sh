#!/usr/bin/env bash
# shellcheck disable=SC2016
set -euo pipefail

REPOSITORY_ROOT="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$REPOSITORY_ROOT"

package_makefiles=(
	amneziawg-go/Makefile
	amneziawg-tools/Makefile
	amneziawg-tools-aliases/Makefile
	amneziawg3/Makefile
	luci-proto-amneziawg3/Makefile
)

for makefile in amneziawg-tools/Makefile amneziawg-tools-aliases/Makefile \
	luci-proto-amneziawg3/Makefile; do
	[[ "$(sed -n 's/^PKG_RELEASE:=//p' "$makefile")" == 3 ]]
done
for makefile in amneziawg3/Makefile; do
	[[ "$(sed -n 's/^PKG_RELEASE:=//p' "$makefile")" == 2 ]]
done
[[ "$(sed -n 's/^PKG_RELEASE:=//p' amneziawg-go/Makefile)" == 4 ]]

if rg -n '^PKG_CPE_ID:=' "${package_makefiles[@]}" >/dev/null; then
	echo 'An unverified CPE identifier is present.' >&2
	exit 1
fi
grep -Fxq 'PKG_MAINTAINER:=AWG OpenWrt3 contributors' \
	luci-proto-amneziawg3/Makefile
grep -Fxq 'LUCI_MAINTAINER:=$(PKG_MAINTAINER)' \
	luci-proto-amneziawg3/Makefile
grep -Fq 'пока намеренно указывают коллективное имя' CONTRIBUTING.md
grep -Fq 'Name <email>' CONTRIBUTING.md
grep -Fq '**UNOFFICIAL / НЕОФИЦИАЛЬНЫЙ ПРОЕКТ.**' README.md
if rg -n '217\.144\.185\.82|217\.144\.185\.' \
		--glob '!.git/**' . >/dev/null; then
	echo 'A production endpoint remains in repository sources.' >&2
	exit 1
fi

grep -Fq 'DEPENDS:=@TARGET_mediatek $(GO_ARCH_DEPENDS) +kmod-tun' \
	amneziawg-go/Makefile
grep -Fq 'CONFLICTS:=amneziawg-go' amneziawg-go/Makefile
grep -Fq 'Package/amneziawg3-go/DEPENDS := $(Package/amneziawg3-go/DEPENDS)$(comma) !amneziawg-go' \
	amneziawg-go/Makefile
grep -Fq 'DEPENDS:=+amneziawg3-go +bash +ip-full +netifd +nftables-json +resolveip' \
	amneziawg-tools/Makefile
grep -Fq 'Package/amneziawg3-tools/DEPENDS := $(Package/amneziawg3-tools/DEPENDS)$(comma) !amneziawg-tools' \
	amneziawg-tools/Makefile
grep -Fq 'CONFLICTS:=amneziawg-tools' amneziawg-tools/Makefile
grep -Fq 'CONFLICTS:=amneziawg-tools' amneziawg-tools-aliases/Makefile
grep -Fq 'Package/amneziawg3-tools-aliases/DEPENDS := $(Package/amneziawg3-tools-aliases/DEPENDS)$(comma) !amneziawg-tools' \
	amneziawg-tools-aliases/Makefile
if rg -n 'EXTRA_DEPENDS:.*!amneziawg-' \
		amneziawg-go/Makefile amneziawg-tools/Makefile \
		amneziawg-tools-aliases/Makefile >/dev/null; then
	echo 'Unversioned APK conflicts must not use EXTRA_DEPENDS.' >&2
	exit 1
fi
grep -Fxq 'define Build/Compile' amneziawg-tools-aliases/Makefile
grep -Fxq 'define Build/Configure' amneziawg-tools-aliases/Makefile
grep -Fq '+luci-i18n-amneziawg3-ru' amneziawg3/Makefile
if grep -Fq 'amneziawg3-tools-aliases' amneziawg3/Makefile; then
	echo 'Default meta-package unexpectedly depends on optional aliases.' >&2
	exit 1
fi
grep -Fq 'amneziawg3-key-helper' amneziawg-tools/Makefile
grep -Fq 'define Package/amneziawg3-tools/prerm' amneziawg-tools/Makefile

grep -Fq 'mediatek/?*)' scripts/install.sh.in
grep -Fq 'only aarch64_cortex-a53 is supported' scripts/install.sh.in
grep -Fq '25.12.*)' scripts/install.sh.in
grep -Fq 'APK_VERSION="$(apk --version' scripts/install.sh.in
grep -Fq 'APK_ARCH="$(apk --print-arch' scripts/install.sh.in
grep -Fq 'MIN_OVERLAY_FREE_KIB=8192' scripts/install.sh.in
grep -Fq 'package_is_installed kmod-tun' scripts/install.sh.in
grep -Fq 'for legacy_package in amneziawg-go amneziawg-tools' \
	scripts/install.sh.in
grep -Fxq 'PREFLIGHT_ROOT=' scripts/router-preflight.sh
if rg -n 'AWG3_PREFLIGHT_ROOT|PREFLIGHT_ROOT="?\$\{' \
		scripts/router-preflight.sh >/dev/null; then
	echo 'Published router preflight must not accept a live-root override.' >&2
	exit 1
fi
grep -Fq "option auto '0'" README.md docs/router-validation.md
grep -Fq 'Gate 2b — netifd protocol discovery' docs/router-validation.md
grep -Fq 'ubus call network reload' docs/architecture.md docs/troubleshooting.md
grep -Fq 'не выполняют restart сами' docs/router-validation.md
grep -Fq 'ifdown <interface>`/`ifup <interface>' docs/architecture.md
grep -Fq 'Для текущего `luci-proto-amneziawg3` `-r3`' README.md
for heading in \
	'OpenWrt release and kernel' \
	'APK package manager' \
	'Storage and free overlay space' \
	'Mount and extroot state' \
	'RAM' \
	'kmod-tun prerequisite' \
	'netifd state' \
	'Network interfaces' \
	'Current rules and routes' \
	'Current AWG and WireGuard processes'; do
	grep -Fq "$heading" scripts/router-preflight.sh
done
if rg -n '(^|[;&|[:space:]])(apk (add|del|update|upgrade)|uci (set|add|delete|commit|revert)|ifup|ifdown|reboot|poweroff|/etc/init\.d/network (reload|restart)|nft (add|delete|flush)|ip (rule|route|link) (add|del|set))([;&|[:space:]]|$)' \
		scripts/router-preflight.sh >/dev/null; then
	echo 'Read-only router preflight contains a mutation command.' >&2
	exit 1
fi

if rg -n '^[[:space:]]*(/etc/init.d/network|ifup|reboot)([[:space:]]|$)' \
		amneziawg-go/Makefile amneziawg-tools/Makefile \
		luci-proto-amneziawg3/Makefile scripts/install.sh.in >/dev/null; then
	echo 'A package or installer hook performs an automatic network mutation.' >&2
	exit 1
fi

grep -Fq 'Jc × Jmax <= 163840' docs/junk-parameter-safety.md
grep -Fq 'проверяет их до запуска `amneziawg-go`' docs/junk-parameter-safety.md
grep -Fq 'Jc <= 128' docs/security-model.md
grep -Fq 'поступает в `awg3 pubkey` только через stdin' docs/architecture.md

acl=luci-proto-amneziawg3/root/usr/share/rpcd/acl.d/luci-amneziawg3.json
ucode=luci-proto-amneziawg3/root/usr/share/rpcd/ucode/luci.amneziawg3
js=luci-proto-amneziawg3/htdocs/luci-static/resources/protocol/amneziawg3.js
for method in generateKeyPair deriveStoredPublicKey generatePresharedKey; do
	grep -Fq "$method" "$acl"
	grep -Fq "$method" "$ucode"
	grep -Fq "$method" "$js"
done

go_version="$(sed -n 's/^PKG_VERSION:=//p' amneziawg-go/Makefile)"
tools_version="$(sed -n 's/^PKG_VERSION:=//p' amneziawg-tools/Makefile)"
[[ "$go_version" == 3.1.* && "$tools_version" == 3.1.* ]]
grep -Fq "AWG_GO_VERSION=${go_version}" scripts/build-sdk.sh
grep -Fq "AWG_TOOLS_VERSION=${tools_version}" scripts/build-sdk.sh
grep -Fq 'Feed-Signing: ${AWG3_FEED_SIGNING_STATUS}' scripts/build-sdk.sh
grep -Fq 'PKG_PO_VERSION:=$(PKG_VERSION)-r$(PKG_RELEASE)' \
	luci-proto-amneziawg3/Makefile
for package_makefile in amneziawg3/Makefile \
	amneziawg-tools-aliases/Makefile; do
	package_name="$(sed -n 's/^PKG_NAME:=//p' "$package_makefile")"
	sed -n "/^define Package\/${package_name}$/,/^endef$/p" \
		"$package_makefile" | grep -Fq '  PKGARCH:=all'
done
grep -Fq 'Package-Count: 6' scripts/verify-apk-feed.sh
[[ "$(rg -c '^validate_metadata .* noarch ' scripts/verify-apk-feed.sh)" == 4 ]]
[[ "$(rg -c '^validate_metadata .* aarch64_cortex-a53 ' \
	scripts/verify-apk-feed.sh)" == 2 ]]
if rg -n '^validate_metadata .* all ' scripts/verify-apk-feed.sh >/dev/null; then
	echo 'APK v3 metadata must use noarch for PKGARCH:=all packages.' >&2
	exit 1
fi
grep -Fq 'package/feeds/awg3/amneziawg-tools/compile' scripts/build-sdk.sh
grep -Fq 'package/feeds/awg3/amneziawg-tools-aliases/compile' scripts/build-sdk.sh
grep -Fq 'make package/index PACKAGE_SUBDIRS="$FEED_DIR"' scripts/build-sdk.sh
if grep -Fxq 'make package/index' scripts/build-sdk.sh; then
	echo 'The SDK build must not index unrelated, incomplete output feeds.' >&2
	exit 1
fi
if rg -n 'package/feeds/awg3/amneziawg3-tools(-aliases)?/compile' \
		scripts/build-sdk.sh >/dev/null; then
	echo 'An SDK target uses a binary package name instead of its feed directory.' >&2
	exit 1
fi
grep -Fq 'umask 022' scripts/build-sdk.sh
grep -Fq 'chmod 0700 "$BUILD_ROOT"' scripts/build-sdk.sh
grep -Fq 'umask 077' scripts/build-sdk.sh
grep -Fq 'chmod 0600 "$APK_PRIVATE_KEY"' scripts/build-sdk.sh
grep -Fq 'UCODE_COMMIT=85922056ef7abeace3cca3ab28bc1ac2d88e31b1' \
	scripts/prepare-ucode-runtime.sh
grep -Fq 'ucode runtime is mandatory in CI' tests/test-ucode-runtime.sh
grep -Fq 'APK metadata, files, index, and solver checks passed.' \
	scripts/verify-apk-feed.sh
grep -Fq '($depends | index($dependency) != null)' \
	scripts/verify-apk-feed.sh
grep -Fq "require_dependency amneziawg3-go '!amneziawg-go'" \
	scripts/verify-apk-feed.sh
grep -Fq "require_dependency amneziawg3-tools '!amneziawg-tools'" \
	scripts/verify-apk-feed.sh
grep -Fq 'test-apk-lifecycle.sh' scripts/verify-apk-feed.sh scripts/lint.sh
grep -Fq 'Forward-AWG2-to-AWG3: verified' \
	scripts/test-apk-lifecycle.sh
grep -Fq 'Reverse-AWG3-to-AWG2: verified' \
	scripts/test-apk-lifecycle.sh
grep -Fq 'Reverse-Aliases-Collision: verified' \
	scripts/test-apk-lifecycle.sh
grep -Fq 'Upgrade-r2-to-r3: verified' scripts/test-apk-lifecycle.sh
grep -Fq 'for component in world package-db manifest payload init-network' \
	scripts/test-apk-lifecycle.sh
grep -Fq 'authoritative-root' scripts/test-apk-lifecycle.sh
grep -Fq 'path == "./var/cache"' scripts/test-apk-lifecycle.sh
grep -Fq 'path == "./var/cache/apk"' scripts/test-apk-lifecycle.sh
grep -Fq 'index(path, "./var/cache/apk/") == 1' \
	scripts/test-apk-lifecycle.sh
grep -Fq 'path == "./lib/apk/db/lock"' scripts/test-apk-lifecycle.sh
grep -Fq 'path == "./var/log/apk.log"' scripts/test-apk-lifecycle.sh
if rg -n 'path == "\./(var|tmp)/\*\*"|index\(path, "\./var/"\)' \
		scripts/test-apk-lifecycle.sh >/dev/null; then
	echo 'Lifecycle housekeeping allowlist is too broad.' >&2
	exit 1
fi
grep -Fq 'assert_no_awg3_packages' scripts/test-apk-lifecycle.sh
grep -Fq 'assert_no_legacy_packages' scripts/test-apk-lifecycle.sh
grep -Fq 'assert_unique_manifest' scripts/test-apk-lifecycle.sh
grep -Fq 'Authoritative-Lifecycle-State: verified' \
	scripts/verify-apk-feed.sh
grep -Fq 'Repeated-r3-Add-Upgrade: verified' \
	scripts/verify-apk-feed.sh
grep -Fq 'negative-dependencies.json' scripts/build-sdk.sh
grep -Fq 'package-identity.json' scripts/build-sdk.sh
grep -Fq 'apk-lifecycle-report.txt' scripts/build-sdk.sh
grep -Fq 'Acceptance-Status: ${AWG3_ACCEPTANCE_STATUS}' \
	scripts/build-sdk.sh
grep -Fq 'Verification-Exit-Code: ${APK_VERIFICATION_STATUS}' \
	scripts/build-sdk.sh
grep -Fq 'unverified-ci-only' scripts/build-sdk.sh docs/release.md
grep -Fq "if: \${{ always() && hashFiles('dist/*.apk') != '' }}" \
	.github/workflows/build.yml
grep -Fq 'awg3-ci-only-${{ github.sha }}-openwrt-25.12.6-mediatek-filogic-aarch64_cortex-a53' \
	.github/workflows/build.yml
grep -Fq 'environment: release-signing' .github/workflows/release.yml
grep -Fq './scripts/prepare-rc-feed.sh dist public "$feed_base"' \
	.github/workflows/release.yml
grep -Fq 'Feed-Signing: signed-release' scripts/prepare-rc-feed.sh
grep -Fq 'Publication-Status: local-only' scripts/prepare-rc-feed.sh
grep -Fq 'signed build revision ${SOURCE_REVISION} does not match HEAD' \
	scripts/prepare-rc-feed.sh
grep -Fq 'Private-Signing-Material-Included: no' scripts/prepare-rc-feed.sh
grep -Fq 'Unsigned build unexpectedly entered the RC feed.' \
	tests/test-rc-feed.sh
grep -Fq '(.[0].info.provides // []) == [($name + "-any")]' \
	scripts/verify-apk-feed.sh
grep -Fq '(.[0].info.replaces // []) == []' \
	scripts/verify-apk-feed.sh
grep -Fq '`./var/cache/apk/**`, `./lib/apk/db/lock`' \
	docs/security-model.md
grep -Fq 'targets/mediatek/filogic/kmods/6.12.112-1-f0a7348f9cb959e1bf4d0447669b031e/packages.adb' \
	scripts/verify-apk-feed.sh
if rg -n 'map\(\.name\)' scripts/verify-apk-feed.sh >/dev/null; then
	echo 'APK v3 dependencies must be validated as strings.' >&2
	exit 1
fi
if rg -n '"\$APK_TOOL".* manifest ' scripts/verify-apk-feed.sh >/dev/null; then
	echo 'The feed verifier must not require an initialized apk database.' >&2
	exit 1
fi
grep -Fq 'scripts/verify-apk-feed.sh' scripts/lint.sh
grep -Fq '*bash) bash -n' scripts/lint.sh

echo 'Repository policy tests passed.'
