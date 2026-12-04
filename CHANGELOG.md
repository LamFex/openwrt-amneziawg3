# Changelog

Все заметные изменения проекта документируются в этом файле.

## Unreleased

- установщик допускает MediaTek `aarch64_cortex-a53` без привязки к модели;
  другие subtarget и устройства пока не проверены;
- обновлены целевой SDK до OpenWrt 25.12.6 и amneziawg-go до 3.1.20261116;
  сборка и испытания на устройстве для этих версий ещё не подтверждены;
- первый userspace-only package set для OpenWrt 25.12.x, собранный и
  проверенный official SDK 25.12.5;
- netifd/UCI protocol `amneziawg3`;
- LuCI interface и peer editor для параметров AWG 3.1;
- collision-safe CLI `awg3`/`awg-quick3`;
- опциональные стандартные aliases;
- pinned SDK build, signed APK feed и GitHub Pages release workflow;
- read-only preflight, rollback и диагностика.
- fail-closed policy `Jc/Jmin/Jmax` до запуска userspace daemon;
- LuCI key RPC без private key в argv или RPC parameters;
- first-install-only installer с exact package/version rollback и безопасными
  временными файлами;
- прежний installer использовал allowlist `board_name=cudy,tr3000-v1`;
- `auto=0` для staged configuration и отдельный netifd discovery gate после
  install/upgrade;
- collision-safe install/upgrade/uninstall lifecycle init facade;
- pre-deinstall teardown while the netifd handler is still installed, with the
  APK 3 non-veto limitation documented;
- OpenWrt package release `-r2` для исправлений release-readiness review.
- APK-native forward/reverse conflict, r2-to-r3 upgrade и repeat-r3 acceptance
  suite с authoritative lifecycle snapshots;
- fail-closed local RC feed staging без production key или публикации;
- installer preflight для APK 3, arch/target, overlay, `kmod-tun`
  и раннего AWG2 conflict stop;
- расширенный read-only device preflight и phased live-device acceptance plan.
