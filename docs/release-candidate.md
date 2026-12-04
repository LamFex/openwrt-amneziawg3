# Release candidate preparation

> Исторический отчёт для baseline `38fc763` и SDK 25.12.5. После обновления
> amneziawg-go и SDK эти результаты и контрольные суммы не подтверждают новую
> сборку. Для нового RC требуется повторить все проверки и обновить отчёт.

Этот документ фиксирует критерии RC до любого доступа к Cudy TR3000 v1.
Подготовка не публикует GitHub Release/Pages feed, не создаёт production key и
не выполняет команды на router.

## Source and package inventory

Verified package source baseline:
`38fc763c189d801a9f7590a7a209b522104b23dc`.

| Package | Version-release | Architecture |
|---|---:|---|
| `amneziawg3` | `3.1.20260814-r2` | `noarch` |
| `amneziawg3-go` | `3.1.20260814-r3` | `aarch64_cortex-a53` |
| `amneziawg3-tools` | `3.1.20260812-r3` | `aarch64_cortex-a53` |
| `amneziawg3-tools-aliases` | `3.1.20260812-r3` | `noarch` |
| `luci-i18n-amneziawg3-ru` | `3.1.20260814-r2` | `noarch` |
| `luci-proto-amneziawg3` | `3.1.20260814-r2` | `noarch` |

RC-only изменения tests/workflow/docs/installer/preflight не меняют эти APK
payloads или metadata и поэтому не требуют `-r4`. Перед tag это утверждение
повторно проверяется через `git diff` package directories.

## Pinned build inputs

- OpenWrt: `25.12.5`;
- target: `mediatek/filogic`;
- package architecture: `aarch64_cortex-a53`;
- SDK archive:
  `openwrt-sdk-25.12.5-mediatek-filogic_gcc-14.3.0_musl.Linux-x86_64.tar.zst`;
- SDK SHA-256:
  `ff4a38a397caa2cfe1c39e18f84ddede14878221b3593c3f2c4cfe24e3ec4c25`.

Каждый preparation run собирается с нуля отдельным `workflow_dispatch` и
сравнивается с предыдущим successful artifact. Сравниваются APK bytes,
`packages.adb`, `package-identity.json`, extracted paths/modes/hashes и
lifecycle evidence. Любой mismatch получает объяснение до RC verdict.

## Latest clean SDK rebuild evidence

Clean `workflow_dispatch` run
[`33235664032`](https://github.com/LamFex/openwrt-amneziawg3/actions/runs/33235664032)
для exact source baseline завершился `SUCCESS`. Artifact содержит
ровно шесть unsigned CI-only APK и verified lifecycle evidence; его
GitHub artifact digest:
`sha256:9967b32898f779ff1b940dfe7a9f9d1003d029a08889d1640e1223dbcb149d3b`.

| APK | Previous run `33191490246` | Rebuild `33235664032` | Result |
|---|---|---|---|
| `amneziawg3-3.1.20260814-r2.apk` | `563893f5962cedd0276533731f1d3714f81cef7da822c3f280e114c71062524e` | `563893f5962cedd0276533731f1d3714f81cef7da822c3f280e114c71062524e` | byte-identical |
| `amneziawg3-go-3.1.20260814-r3.apk` | `9f18e6f75704b2b92526190c3131a00c129424ea285563750abc7964e0b02f99` | `883e914e9cb92c6aa0168dd427e296a3eb18b5c76731760f06ff336fe597de52` | build-ID-only difference |
| `amneziawg3-tools-3.1.20260812-r3.apk` | `6fab34c85a5843dd740b3282f6bd3e25afa5c9ae2bd114378a2bede096ce3a46` | `6fab34c85a5843dd740b3282f6bd3e25afa5c9ae2bd114378a2bede096ce3a46` | byte-identical |
| `amneziawg3-tools-aliases-3.1.20260812-r3.apk` | `6c08b8c8bf854555959630babb87355d21844963c4d4da21f23c339869e89759` | `6c08b8c8bf854555959630babb87355d21844963c4d4da21f23c339869e89759` | byte-identical |
| `luci-i18n-amneziawg3-ru-3.1.20260814-r2.apk` | `e29599d8e16a728b8dbd2acd9608fb89209bc59c5c2e70604079c030e2b62f15` | `8ecc17440ce19c1172387eeff05e46053cdd171d3cfd95a0c59fb31dbcf8a2f7` | checkout-mtime-only difference |
| `luci-proto-amneziawg3-3.1.20260814-r2.apk` | `c25c3fdee28b41add9103d3d08682d6db17a3493e5ffdf2fd6dced641cddddbb` | `d5f06b12c5383f739b50b341586e2fc566053aeb3477015dcc70479eb9336bf8` | checkout-mtime-only difference |

The Go payload has the same size, mtime, module/build settings and functional
bytes. Exactly 60 bytes differ: the 20-byte GNU build ID and the first two
20-byte Go build-ID components. The remaining two Go build-ID components are
identical; zeroing only those three note ranges makes both binaries
byte-identical. LuCI extracted file contents and modes are identical; only
payload mtimes changed from the previous checkout time
`2026-08-28T16:45:41Z` to the rebuild checkout time
`2026-08-29T05:13:45Z`. `packages.adb` consequently changes because it records
the changed package hashes and sizes. Exact package identity, dependencies,
installed paths, solver plan, verification summary and sanitized verification
log are identical. Therefore the rebuild is semantically reproducible, but not
fully byte-for-byte reproducible.

This run validates the committed baseline only. The RC-preparation changes in
this working tree remain local and must receive a separate review plus an
authorized commit/push before their exact revision can be rebuilt in CI.

## Signing status and feed gate

Production key status для текущей подготовки: **NOT CREATED**. Ни local key
file, ни GitHub repository/environment secret не считаются допустимой заменой
offline key ceremony.

Будущий key:

- EC P-256 private PEM, offline generation only after confirmation;
- parent mode `0700`, private file mode `0600`;
- protected GitHub environment `release-signing` с required reviewers;
- environment secret `AWG3_APK_PRIVATE_KEY_B64`;
- public filename `awg-openwrt3.pem`;
- file SHA-256 pin плюс SPKI DER SHA-256 fingerprint;
- две раздельные encrypted offline backup copies и restore test.

До появления и отдельного одобрения этого key реальный signed RC feed имеет
статус **BLOCKED / NOT ASSEMBLED**. Unsigned CI artifact остаётся только
reproducibility evidence и не подключается к APK repositories.

После signed build `scripts/prepare-rc-feed.sh` формирует локальный layout,
проверяет exact package metadata/lifecycle/public key и записывает
`Publication-Status: local-only`. Только новый отдельный approval может
разрешить tag или publication.

## Installer RC gates

Rendered installer обязан до transaction проверить:

- exact `board_name=cudy,tr3000-v1`;
- OpenWrt `25.12.x`, target `mediatek/filogic`, kernel `6.12.x`;
- APK 3 и фактический `apk --print-arch=aarch64_cortex-a53`;
- минимум 8192 KiB свободного overlay;
- matching `kmod-tun` уже установлен;
- отсутствие `amneziawg-go` и `amneziawg-tools`;
- отсутствие чужого runtime/init ownership;
- first-install-only package state.

Он сохраняет rollback snapshot до key/feed/package mutation, никогда не
удаляет AWG2, не создаёт UCI interface и не вызывает network restart, `ifup`
или reboot. Exact fixture gates находятся в `tests/test-installer.sh`.

## Documentation and device gates

- supported hardware: только Cudy TR3000 v1;
- supported firmware: OpenWrt 25.12.x, tested build/SDK 25.12.5;
- install/upgrade/uninstall/rollback/diagnostics: `README.md`;
- signing, staging, rotation/revocation: `docs/release.md`;
- security boundaries: `docs/security-model.md`;
- troubleshooting: `docs/troubleshooting.md`;
- live phases A–K: `docs/router-validation.md`.

`scripts/router-preflight.sh` готов только для последующего read-only запуска.
Даже его копирование/выполнение на router требует отдельного разрешения.

## Stop conditions

RC остаётся `NO-GO`, если отсутствует хотя бы одно из следующего:

- clean exact source revision и зелёный full static suite;
- clean official SDK rebuild и объяснённая reproducibility;
- exact six-APK metadata/lifecycle evidence;
- approved production key и locally verified signed feed — перед install phase;
- reviewed installer/preflight and rollback plan;
- отдельное разрешение владельца для каждой live-device phase.
