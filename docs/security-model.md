# Security model

## Защищаемые данные

- client private key;
- preshared key;
- header protection key;
- полный client profile;
- APK signing private key;
- router backup и management credentials.

## Меры

- runtime config создаётся только как pipe в `awg3 syncconf`;
- LuCI RPC вызывает фиксированный `/usr/libexec` helper через core
  `system(argv)`, без shell evaluation, и получает результат через анонимный
  pipe;
- private key поступает в `awg3 pubkey` через stdin, а не argv; key RPC не
  пишет ключи в файл и не логирует их;
- public key сохранённого interface вычисляется helper после чтения private
  key из UCI по проверенному имени section, поэтому LuCI не отправляет private
  key как RPC parameter;
- router preflight редактирует чувствительные UCI options и production endpoint;
- Git игнорирует profiles, PEM и key files;
- release job требует отдельный base64 secret только из protected GitHub
  environment `release-signing` с required reviewers;
- public feed содержит только APK, signed index, public key и checksums.

UCI остаётся persistent secret store OpenWrt. Права
`/etc/config/network` и backup-файлов должны быть root-only.

## Supply chain

Upstream sources закреплены tag, version и SHA-256. OpenWrt SDK закреплён
точным filename и SHA-256. GitHub Actions закреплены immutable commit SHA.

Обычный CI создаёт unsigned artifact с пометкой `test-only` и вообще не
получает signing secret. Такой artifact нельзя подключать как production feed.
Только trusted tag workflow после environment approval может получить
dedicated signing secret; release workflow fail-closed при отсутствии
environment или key. Обычный push/PR/workflow_dispatch не получает этот
secret.

Для APK в OpenWrt 25.12 используются ожидаемые build-system filenames
`private-key.pem` и `public-key.pem`; release job проверяет, что private key —
EC P-256, а в artifacts копируется только public key.

Production key создаётся только вручную на offline/secured машине после
отдельного подтверждения. Parent directory имеет mode `0700`, private PEM —
`0600`; backup состоит минимум из двух раздельно хранимых зашифрованных копий.
Public file публикуется как `awg-openwrt3.pem`. Installer pin использует
SHA-256 точных PEM bytes, а release provenance дополнительно содержит SHA-256
DER SubjectPublicKeyInfo. При компрометации tag/release deployment
останавливается, environment secret отзывается и выпускается отдельная trust
migration; старый key не заменяется молча.

`scripts/prepare-rc-feed.sh` не умеет создавать или принимать private key. Он
принимает только already-signed verified build, проверяет exact package set,
metadata, public key, lifecycle evidence и формирует локальный layout с
`Publication-Status: local-only`. Unsigned artifact никогда не превращается
этим скриптом в release feed.

## Package collision boundary

В OpenWrt 25.12 package `CONFLICTS` сохраняется для декларативной и
IPK-совместимости, но реальный APK solver получает запреты через отрицательные
runtime dependencies. `amneziawg3-go` содержит `!amneziawg-go`, а
`amneziawg3-tools` и `amneziawg3-tools-aliases` содержат
`!amneziawg-tools`. Package Makefiles добавляют их в сформированный
`Package/<name>/DEPENDS` только для APK и после `BuildPackage`: так menu/Kconfig
dependencies остаются обычными, а APK получает точный unversioned conflict.

CI извлекает эти строки из metadata собранных APK, затем выполняет реальные
disposable transactions в обоих направлениях. Проверяются nonzero solver
result, неизменные world/package database/files и отсутствие partial install.
Отдельный fixture проверяет upgrade затронутых packages с `-r2` на `-r3`,
сохранение конфигурации и unrelated package.

Для rejected transaction authoritative snapshots отдельно фиксируют APK
`world`, package DB без transient lock, exact package manifest с versions,
AWG2/AWG3 payload, aliases/symlinks, config, init и network state. Дополнительный
полный root guard допускает изменения только в `./var/cache`, точном
`./var/cache/apk/**`, `./lib/apk/db/lock` и `./var/log/apk.log`. Это служебные
side effects самого apk, не package lifecycle state. Любой другой changed path
остаётся fail-closed ошибкой; широких исключений `/var/**` или `/tmp/**` нет.

После успешной APK compilation unsigned workflow сохраняет APK, checksums,
sanitized metadata и verification log даже при последующем падении acceptance
test. Такой artifact имеет commit/SDK target в имени и явный статус
`unverified-ci-only`; красный build остаётся красным, artifact не является
release/feed и не содержит signing private key.

`pre-install` script остаётся диагностическим defense-in-depth, но не считается
security boundary и не заменяет solver constraint. `--force`,
`--force-overwrite` и автоматическое удаление AWG2 не поддерживаются.

## Process authority

Только netifd создаёт foreground daemon через `proto_run_command` и завершает
его через `proto_kill_command`. PID files и поиск/kill по имени не
используются.

При pre-existing link или UAPI socket helper не присваивает их себе и не
удаляет.

## Junk packet allocation

Userspace runtime выделяет junk packet buffers на основе `Jc`, `Jmin` и
`Jmax`, поэтому формальная ширина UAPI `uint16` не является безопасной
политикой пакета. Backend и LuCI принимают только полный набор с пределами
`Jc <= 128`, `Jmax <= 1280`, строгим `Jmin < Jmax` и бюджетом
`Jc * Jmax <= 163840`. Проверка выполняется до запуска daemon. Детали и ссылки
на закреплённый upstream: [junk-parameter-safety.md](junk-parameter-safety.md).

## Installer rollback

One-command installer предназначен только для первой установки. До mutation
он сохраняет полный список имён/версий пакетов, world, feed, public key и init
facade. При ошибке он временно защищает все ранее установленные пакеты в world,
удаляет только новые package names, повторяет удаление broken-script package с
`--no-scripts`, восстанавливает прежние версии и сравнивает итог с snapshot.

Rollback может остаться неполным, если репозиторий больше не предоставляет
точную прежнюю версию или сам APK/database повреждён. В этом случае installer
явно печатает `ROLLBACK INCOMPLETE` и путь к root-only snapshot; он не заявляет
успех и не изменяет сеть.

Имена и точные версии snapshot читаются через machine-oriented APK 3 query
fields (`--summarize name`/`--summarize package`), а не через нестабильный для
парсинга human-readable вывод `apk info`.

Отдельное ограничение APK 3.0.5: nonzero pre-deinstall script не запрещает
удаление package files. Поэтому uninstall должен подтвердить остановку всех
AWG3 interfaces отдельной командой до `apk del`; package hook является
defense-in-depth и диагностическим сигналом.

## Routes и firewall

Основной netifd path не вызывает `awg-quick3`. Routes создаются только из
AllowedIPs peer с explicit `route_allowed_ips=1`. Default — 0.

Compatibility command `awg-quick3` может менять policy routing и firewall
только при явном запуске пользователя. Он не запускается package hooks,
init script или LuCI автоматически.

## Не покрывается

- компрометация root на роутере;
- безопасность существующего VPS/server container;
- неподдерживаемая firmware или архитектура;
- ручное выполнение произвольных hooks в awg-quick profile;
- защита secrets, скопированных пользователем в issue/log.
