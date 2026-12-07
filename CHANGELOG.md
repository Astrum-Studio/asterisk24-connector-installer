# Changelog

## Unreleased
- **Fix (docker): recordings were lost — `Recording is not ready: /tmp/<name>.mp3`.** `worker-recording` converts wav→mp3 and `worker-outbox` uploads it, but they are separate read-only containers with private `/tmp`. Now both mount the named volume `connector-state` (`/var/lib/connector-state`, `CONNECTOR_STATE_DIR`); the recordings directory stays `:ro`. A one-shot `state-init` service (busybox) sets the owner (`CONNECTOR_UID`, default 1000).
- **Migration:** nothing manual. `connectorctl update` replaces `docker-compose.yml`, `docker compose up -d --remove-orphans` creates the volume and runs `state-init`. Local mounts in `docker-compose.override.yml` (ffmpeg, extra recordings) keep working. Recordings that failed before the fix are re-sent only if their outbox events are still pending.
- Native: not affected — both units use `StateDirectory=connector` (shared `/var/lib/connector`, `STATE_DIRECTORY` is set by systemd); covered by a test.
- Update health-check ignores finished one-shot containers (exit 0). Tests: `tests/test-state-volume.sh`.

- **Native: ffmpeg is installed with the connector** (apt / dnf / yum; best-effort — a failure only prints a warning and the manual command). Without ffmpeg the connector skips wav→mp3 conversion of recordings.
- `connectorctl doctor`: new ffmpeg check — a **warning** (not a failure) with an install hint, because conversion is a per-portal option (`recording_convert_mp3`).
- Existing native installs: `sudo apt-get install -y ffmpeg` (or `dnf install ffmpeg`); `doctor` shows the exact command. `connectorctl update` does not install packages.
- README: what `connectorctl update` replaces and what stays with the user. Tests: `tests/test-ffmpeg.sh`.

## v1.0.8

- `connectorctl update`: real updates for **native and docker** — `--check` (latest version + CHANGELOG, exit code 0/10/11), minor/patch within the current major by default, `--allow-major`, `--version vX.Y.Z` (including downgrade). Native: release binary + `SHA256SUMS` verification, atomic swap, previous version kept in `.rollback/`. Docker: `CONNECTOR_VERSION` in `.env`, `compose pull` + `up -d`.
- Safety: lock file, backup before update, migrations, health-check, **automatic rollback** (DB restored from the backup only if migrations ran).
- `connectorctl auto-update enable|disable|status`: systemd timer (cron fallback), minor/patch only (never major), night window, **on by default**: enabled by the installers (`--no-auto-update` to opt out) and, on existing installs, by the next manual `update` (announced in its output; not re-enabled after `auto-update disable`). A release that was rolled back is not retried until a newer one appears. Results go to the journal and `status` only.
- Docker installs now get `connectorctl` and `.install-meta`.
- Offline tests: `tests/test-update.sh`.

- **Workday worker out of the box:** docker `worker-workday` service (command `worker workday`, heartbeat healthcheck `/tmp/connector-workday.heartbeat`, enabled by default) and native `connector-workday.service` (installed and enabled by install-native, removed by uninstall-native, available in `connectorctl logs|start|stop|restart workday`). The worker stays idle until the feature is enabled in the app settings; no manual compose/`connector.yaml` edits needed (a custom `connector.yaml` mount stays optional).
- `connectorctl sync-units`: installs and starts missing systemd units on existing native installs.
- **Migration:** docker — bump `CONNECTOR_VERSION`, replace `docker-compose.yml` with the one from the release, `docker compose pull && docker compose up -d --remove-orphans`. Native — update, then `sudo connectorctl sync-units`.
- Tests: `tests/test-workday.sh` (+ CI, shellcheck).

## v1.0.3 (2026-10-22) — supported

- Fix native install as root: `migrate` via `runuser` (was `${SUDO} -u` → `-u: command not found`).

## v1.0.1 (2026-10-22)

- **Install:** `curl` autoinstaller from **GitHub Releases** (not `raw.githubusercontent.com`).
- Native: binary + `SHA256SUMS` from this release; Docker: public `ghcr.io/astrum-studio/asterisk24-connector`.
- Autoinstaller: no `git`, works with `curl | bash -s`.
- Optional `--ghcr-token` only for private registries.

## v1.0.0 — deprecated

Broken install paths (raw CDN cache, bad `SHA256SUMS` paths, piped autoinstaller). **Use v1.0.1.**

## v1.0.3
- Alembic migrations in native binary tarball.

## v1.0.4
- connectorctl + uninstall-native; install symlink to /usr/local/bin.


## v1.0.7
- Fix: add missing scripts/lib/detect-recordings.sh (connectorctl failed to source it).
- Connector: opt-in AMI inbound redirect, Bitrix workday queue pause, call trace (see connector release).
