# Выпуск signed APK feed

## 1. Release key

Production signing key не создаётся build script, CI или RC tooling. Его
создание — отдельная maintainer-операция после явного подтверждения. До этого
signed RC feed обязан оставаться заблокированным.

После подтверждения создайте отдельный EC P-256 key на доверенной
offline/secured машине, не в GitHub runner и не внутри working tree:

```sh
umask 077
openssl ecparam -name prime256v1 -genkey -noout -out awg-openwrt3-private.pem
openssl ec -in awg-openwrt3-private.pem -pubout -out awg-openwrt3.pem
base64 < awg-openwrt3-private.pem | tr -d '\n'
```

Private key хранится в каталоге с mode `0700`, сам файл — `0600`. Последнюю
строку сохраните только как environment secret `AWG3_APK_PRIVATE_KEY_B64` в
GitHub environment `release-signing`. Для environment обязательны required
reviewers и запрет deployment из произвольных branches/tags. Repository-level
secret с тем же именем не используется.

Private PEM и base64 value запрещено добавлять в repository, issue, chat,
Actions log, artifact, release или обычный CI. Offline backup — минимум две
зашифрованные копии на разных физических носителях с документированными
custodians и периодической restore-проверкой. Base64 Actions value не является
backup.

Публикуемый файл называется `awg-openwrt3.pem`. Для него фиксируются два
значения:

```sh
# Pin точных опубликованных PEM bytes, используемый installer:
sha256sum awg-openwrt3.pem

# Стабильный fingerprint SubjectPublicKeyInfo:
openssl pkey -pubin -in awg-openwrt3.pem -outform DER |
  sha256sum
```

Оба fingerprint публикуются в prerelease notes и минимум по одному второму
каналу, независимому от GitHub Pages.

## 2. Pre-release gates

```sh
make verify
./scripts/verify-upstream.sh
./scripts/verify-patches.sh
```

Затем дождитесь зелёного workflow **Build OpenWrt APKs** и проверьте artifact:

- шесть expected APK;
- unsigned test `packages.adb`;
- `SHA256SUMS`;
- `build-info.txt`;
- `ci-artifact-status.txt` с `verified-ci-only` для зелёного unsigned build;
- `package-identity.json` с name/version/arch/Depends/Provides/Replaces;
- package metadata и отсутствие secrets;
- `negative-dependencies.json` с APK-native AWG2 conflicts;
- `apk-lifecycle-report.txt` с forward, reverse, partial и upgrade evidence.

Artifact workflow называется
`awg3-ci-only-<commit>-openwrt-25.12.6-mediatek-filogic-aarch64_cortex-a53`.
Если APK compilation завершилась, но последующий verifier упал, workflow всё
равно сохраняет checksummed evidence с `unverified-ci-only` и sanitized
`verification-run.log`; сам workflow остаётся красным. Такой artifact нужен
только для диагностики и не разрешает tag, feed, installer или release.

Public key появляется только в trusted tag build, который требует dedicated
protected-environment secret. Обычный CI этот secret не получает и private
key не создаёт.

## 3. Local RC feed staging

После успешного signed build скачайте artifact в отдельный приватный каталог и
выполните без публикации:

```sh
./scripts/prepare-rc-feed.sh \
  /path/to/verified-signed-dist \
  /path/to/new-rc-staging \
  https://LamFex.github.io/openwrt-amneziawg3/feed
```

Скрипт принимает только `signed-release`/`verified` build, точные шесть APK,
корректные negative dependencies, P-256 public key и полный lifecycle report.
Unsigned CI artifact, отсутствующий key, mismatch checksum или существующий
output directory приводят к fail-closed отказу. Скрипт ничего не загружает в
GitHub и не меняет router.

Локальный layout:

```text
RC-PROVENANCE.txt
SHA256SUMS
install.sh
feed/
  awg-openwrt3.pem
  aarch64_cortex-a53/
    packages.adb
    <six APK files>
evidence/
  build-info.txt
  build-SHA256SUMS
  package-identity.json
  negative-dependencies.json
  apk-lifecycle-report.txt
  verification-summary.txt
  ...
```

## 4. Versioning

- upstream version находится в `PKG_VERSION`;
- OpenWrt-specific rebuild увеличивает `PKG_RELEASE`;
- repository release использует semver tag, например `v0.1.0-rc.1`;
- release остаётся prerelease до device validation.

Не перемещайте опубликованный tag и не переиспользуйте package
version-release с другим содержимым.

Для текущего RC package inventory остаётся:

- `amneziawg3` `3.1.20260814-r2`;
- `amneziawg3-go` `3.1.20261116-r4`;
- `amneziawg3-tools` `3.1.20260812-r3`;
- `amneziawg3-tools-aliases` `3.1.20260812-r3`;
- `luci-i18n-amneziawg3-ru` `3.1.20260814-r3`;
- `luci-proto-amneziawg3` `3.1.20260814-r3`.

Изменения только в tests/workflow/docs/RC tooling не меняют installed package
payload или metadata и не требуют `-r4`. Любое изменение package payload,
dependency, hook или runtime требует отдельного revision review.

## 5. Tag

Commit, push и создание tag выполняются только после отдельного review и
явного подтверждения maintainer. Перед tag maintainer отдельно создаёт и
защищает environment `release-signing`; отсутствие environment/key блокирует
job до публикации. Tag запускает:

1. SDK build;
2. signing APK repository index `packages.adb`;
3. GitHub Release;
4. GitHub Pages feed;
5. rendering installer с feed URL и public-key SHA-256.

GitHub repository Settings → Pages должен использовать **GitHub Actions** как
source.

## 6. После публикации

- скачать release archive и сверить `SHA256SUMS`;
- проверить signature/index на clean OpenWrt 25.12.6 lab device;
- выполнить package-only Gate 2;
- затем router validation Gates 3–6;
- только после evidence снять prerelease.

## 7. Key rotation and revocation

При подозрении на компрометацию:

1. остановить release workflow;
2. отозвать secret;
3. не удалять старые releases без advisory;
4. пометить затронутые releases/feed как недоверенные, не удаляя forensic
   evidence;
5. создать новый key только на offline/secured машине и отдельный trust
   migration prerelease;
6. опубликовать fingerprints обоих ключей и инструкции удаления старого key
   из `/etc/apk/keys`;
7. удалить старый Actions secret только после сохранения incident evidence и
   проверить, что новый ключ невозможно использовать из обычного CI.
