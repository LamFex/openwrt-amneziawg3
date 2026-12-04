# План проверки на Cudy TR3000 v1

Этот документ отделяет разработку пакета от действий на production router.
Каждый mutation gate требует отдельного подтверждения владельца.

## Gate 0 — локальная проверка

- `make verify`;
- upstream archive hashes;
- clean patch dry-run;
- build официальным SDK;
- наличие всех APK, `packages.adb`, public key и `SHA256SUMS`;
- secret scan artifacts и Actions logs.
- регрессионные fixture-тесты installer rollback, init lifecycle, LuCI RPC и
  граничных значений `Jc/Jmin/Jmax`.

Результат: **GO** только при полностью зелёном CI.

## Gate 1 — read-only router audit

Запустить `scripts/router-preflight.sh` без установки. Зафиксировать:

- `DISTRIB_RELEASE=25.12.x` и отдельно целевую версию `25.12.6`;
- `DISTRIB_ARCH=aarch64_cortex-a53`;
- `DISTRIB_TARGET=mediatek/filogic` и `apk --print-arch`;
- `board_name=cudy,tr3000-v1` (display model — только дополнительный сигнал);
- фактическую kernel version;
- APK version, свободное место, mount/extroot и RAM;
- installed AWG2/WireGuard packages;
- наличие matching `kmod-tun`;
- владельцев `/usr/bin/awg` и `/usr/bin/awg-quick`;
- netifd state, interfaces, rules/routes и доступность управления.

Даже этот read-only запуск выполняется только после отдельного разрешения
владельца устройства. На этапе RC preparation подготавливается только команда;
SSH-сессия не открывается.

Если kernel остаётся 6.6.x при заявленном OpenWrt 25.12.6, остановиться и
определить происхождение firmware.

## Gate 2 — package-only install

После подтверждения:

1. backup feed/key и package list;
2. установить public key и feed;
3. `apk add amneziawg3`;
4. проверить installed files и package ownership;
5. убедиться, что не появился новый interface/process/route/firewall rule;
6. убедиться, что WireGuard/AWG2 продолжают работать.

Если установлен `amneziawg-go` или `amneziawg-tools`, APK solver должен
отклонить установку до transaction из-за `!amneziawg-go` либо
`!amneziawg-tools`. Это ожидаемый stop condition. Не использовать `--force`,
`--force-overwrite` и не удалять AWG2 в рамках этого gate.

На этом gate UCI network не редактируется. Installer обязан завершиться
сообщением, что работающий netifd ещё не обнаружил новый protocol handler;
`ifup amneziawg3` пока не выполняется.

## Gate 2b — netifd protocol discovery

Это отдельная network-mutation операция и отдельное подтверждение владельца.
Выбрать одно:

- контролируемый `/etc/init.d/network restart` с локальным/резервным доступом;
- плановый reboot с теми же условиями rollback.

`ubus call network reload`, перезапуск `rpcd` и очистка LuCI cache не заменяют
этот gate. До restart/reboot не должно быть конфигурации с автоматическим
запуском; package hooks и installer не выполняют restart сами.

## Gate 3 — disabled configuration

Создать UCI interface с `option auto '0'`, но не поднимать его. Сохранить:

- `/etc/config/network`;
- `ip rule`, `ip route show table all`;
- `nft list ruleset`;
- remote management path.

Проверить `uci changes`, LuCI rendering и redaction. После согласованного
network restart/reboot доказать, что interface не поднялся автоматически.
Не публиковать profile.

## Gate 4 — split-route handshake

Сначала разрешить только адрес/подсеть, не перехватывающую default route:

- `route_allowed_ips=0` либо узкий AllowedIPs;
- поднять интерфейс;
- проверить `ubus`, process ownership и `awg3 show`;
- дождаться свежего handshake;
- проверить, что management и обычный internet не изменились;
- остановить интерфейс и подтвердить clean teardown.

## Gate 5 — controlled full tunnel

Только после отдельного подтверждения:

- обеспечить out-of-band или локальный rollback;
- добавить endpoint host dependency;
- включить routes для `0.0.0.0/0`/`::/0`;
- проверить DNS, MTU, routing и firewall;
- измерить доступность;
- выполнить rollback drill.

## Gate 6 — lifecycle

- reboot с configured interface;
- `restart` и `status` init facade;
- точечный `apk upgrade` на увеличенный `PKG_RELEASE`;
- после текущего upgrade без изменения schema — отдельно согласованный
  `ifdown`/`ifup` только AWG3 interface; проверить новый process/runtime;
- для release с изменённой handler metadata/schema — отдельно согласованный
  network restart/reboot; простой reload metadata не обновляет;
- downgrade/rollback test;
- uninstall aliases и основной package set одной транзакцией, без удаления
  UCI; повторный uninstall должен быть no-op;
- повторная установка.

## Точный live-device acceptance plan

Каждая фаза заканчивается отчётом и STOP. Следующая change-фаза начинается
только после нового явного подтверждения владельца.

### Phase A — read-only preflight

После отдельного разрешения передать на router только просмотренный
`scripts/router-preflight.sh`, сверить его SHA-256 и выполнить `sh` без
параметров. Сохранить redacted output локально, не в repository. Не выполнять
`apk update`, UCI writes, service restart или reboot.

### Phase B — root-only snapshot

После отдельного подтверждения создать `/root/awg3-acceptance-<UTC>/` с mode
`0700` и сохранить:

- machine-oriented installed package names/versions и `/etc/apk/world`;
- `/etc/apk/keys` и repository lists с сохранением modes;
- `uci export network` и `uci export firewall` с mode `0600`;
- `ip link`, `ip address`, `ip rule`, all route tables и `nft list ruleset`;
- owners/hashes relevant AWG/WireGuard files и init links;
- список processes без tunnel secrets.

Сразу проверить читаемость snapshot и записать точные команды восстановления.

### Phase C — install RC feed trust and URL

После отдельного подтверждения сверить public-key PEM checksum и SPKI
fingerprint по независимому каналу, установить только `awg-openwrt3.pem` и
добавить только RC `packages.adb` URL. Затем выполнить `apk update` и
проверить policy/solver plan без `--force`. Любое предложение удалить AWG2 или
несвязанный package — STOP и восстановление feed/key snapshot.

### Phase D — package-only APK install

После отдельного подтверждения запустить reviewed installer либо точный
`apk add amneziawg3` без aliases, если short command paths заняты. Установка
должна отказаться до transaction при `amneziawg-go` или `amneziawg-tools`.
После успеха не выполнять `ifup`, network restart или reboot.

### Phase E — installed payload verification

Сверить exact six package versions, ownership и SHA-256 installed files,
`/usr/bin/amneziawg-go`, `awg3`, `awg-quick3`, LuCI JS/RPC и
`/lib/netifd/proto/amneziawg3.sh`. Доказать отсутствие нового interface,
process, route и firewall diff. AWG2/WireGuard должны остаться неизменными.

### Phase F — controlled netifd discovery

После отдельного подтверждения и только с local/out-of-band rollback выбрать
один вариант: `/etc/init.d/network restart` либо planned reboot. До операции
AWG3 UCI interface отсутствует. После неё подтвердить management connectivity
и доступность protocol handler, не создавая tunnel.

### Phase G — isolated disabled AWG3 interface

После отдельного подтверждения добавить UCI interface/peer с
`option auto '0'`, `route_allowed_ips=0` и узким test `AllowedIPs`, используя
только проверенный client profile. Сохранить `uci changes network`; private,
preshared и header-protection keys не выводить в evidence. Не применять
default route.

### Phase H — handshake test

После отдельного подтверждения выполнить явный `ifup <test-interface>`,
проверить tracked userspace process, successful UAPI readiness и свежий
handshake. Одновременно контролировать existing management path и AWG2.
Завершить `ifdown` и доказать clean process/link/socket teardown.

### Phase I — routing and data test

Снова поднять только isolated interface, проверить трафик лишь к согласованному
test address/subnet, MTU и packet counters. Default route, DNS и firewall не
менять. Full tunnel — отдельная последующая операция после ещё одного
подтверждения и out-of-band rollback.

### Phase J — reboot persistence

После отдельного подтверждения выполнить planned reboot. Сначала доказать, что
`auto '0'` не поднял test tunnel; затем вручную поднять его, повторить
handshake/data checks и остановить. Проверить AWG2/WireGuard и management.

### Phase K — rollback acceptance

После отдельного подтверждения остановить AWG3 interface, удалить project
packages одной документированной transaction, восстановить UCI/feed/key из
Phase B и выполнить только необходимый controlled network lifecycle. Проверить
отсутствие residual AWG3 process/link/socket/routes, точное сохранение AWG2 и
успешную повторную package-only установку либо зафиксировать STOP condition.

## Обязательные стоп-условия

- неизвестный владелец link/socket/process;
- пропала remote management connectivity;
- изменился существующий AWG2/WireGuard;
- package manager предлагает удалить или заменить несвязанные пакеты;
- kernel/release/architecture не совпадают;
- secret оказался в log или artifact;
- firewall/route diff выходит за согласованный scope.
