English | [简体中文](operations.zh-CN.md)

This guide covers the day-to-day commands for LiteArm Robot Client: service control, logs, updates, rollback, diagnostics, and backups. It assumes the client is installed under `/opt/litearm-robot-client` with the `litearm` system user.

# Operations

## 1. Command overview

| Command | Purpose | Root |
| --- | --- | --- |
| `litearm version` | Print the installed version and platform information. | No |
| `litearm status` | Show the systemd service state. | No |
| `litearm logs` | Print recent service logs. | No |
| `litearm doctor` | Check host, hardware, configuration, and connectivity. | Yes for hardware checks |
| `litearm setup` | Create or update `/etc/litearm/config.local.json`. | Yes |
| `litearm start` | Start the service. | Yes |
| `litearm stop` | Stop the service gracefully. | Yes |
| `litearm restart` | Restart the service. | Yes |
| `litearm update` | Install a newer release. | Yes |
| `litearm rollback` | Return to the previously installed release. | Yes |
| `litearm diag` | Write a redacted diagnostic bundle. | Yes |
| `litearm uninstall` | Remove the application; keep configuration and data. | Yes |

## 2. Service control

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
sudo systemctl restart litearm-robot-client
sudo systemctl stop litearm-robot-client
```

The service runs as the `litearm` user with supplementary groups `dialout` and `video`, and with `CAP_NET_RAW` for SocketCAN. It logs to journald.

**Do not** use `kill -9` on the client process. A forced kill can drop the arm
out of a controlled hold. Use `litearm stop` or `systemctl stop`.

In the teleoperation record mode, `teleop.stop_recording` returns before the
camera videos finish encoding. Wait for the `Encoded N video(s) for episode`
log before you stop the service, disconnect, or upload. A forced stop loses
the videos still in the encoding queue.

## 3. Logs

```bash
litearm logs
litearm logs -f
litearm logs --since "2026-12-03 14:00"
```

`litearm logs` wraps `journalctl -u litearm-robot-client`. If journal access is restricted for your account, run `sudo litearm logs`. If the service fails to start, the journal shows the startup error before the service reaches the MQTT listener.

## 4. Updates and rollback

```bash
sudo litearm update --check
sudo litearm update
sudo litearm update --version 0.1.1
sudo litearm rollback
```

The updater:

1. Resolves the requested release.
2. Downloads the package and `SHA256SUMS`.
3. Verifies the checksum.
4. Installs the new version under `/opt/litearm-robot-client/<version>`.
5. Switches the `current` symlink.
6. Restarts the service.

Configuration under `/etc/litearm` and data under `/var/lib/litearm` are not modified. The previous version stays installed so `rollback` can switch back.

For a private release channel, put `LITEARM_RELEASE_TOKEN` in `/etc/litearm/client.env`. The service unit loads that file when it exists.

## 5. Diagnostics

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

The bundle contains:

- `litearm version` output.
- `litearm doctor` output.
- The redacted client configuration.
- Recent service logs.
- USB, serial, video, and CAN device summaries.

When `collection_robot` is configured, the doctor output also covers the pinned
reference checkout, the bridge port, both camera selectors, and the gripper
calibration source.

The bundle never contains the MQTT password, model tokens, object-storage secrets, or signed URLs. Inspect the archive before sending it outside your organization.

## 6. Backup and restore

Back up configuration and data:

```bash
sudo tar -czf /tmp/litearm-backup.tar.gz -C / \
  etc/litearm var/lib/litearm
```

Restore on the same host after reinstalling:

```bash
sudo systemctl stop litearm-robot-client
sudo tar -xzf /tmp/litearm-backup.tar.gz -C /
sudo chown -R litearm:litearm /etc/litearm /var/lib/litearm
sudo systemctl start litearm-robot-client
```

**Do not** restore a backup from a different robot onto a production host without reviewing the device ID, calibration, and payload values.

## 7. File layout

| Path | Purpose |
| --- | --- |
| `/opt/litearm-robot-client/<version>` | Installed application and virtual environment. |
| `/opt/litearm-robot-client/current` | Symlink to the active version. |
| `/etc/litearm/config.local.json` | Client configuration, mode 0600. |
| `/etc/litearm/client.env` | Optional environment secrets, mode 0600. |
| `/var/lib/litearm/datasets` | Recorded datasets. |
| `/var/lib/litearm/calibration` | Per-device calibration files. |
| `/var/lib/litearm/logs` | Client log files. |
| `/usr/local/bin/litearm` | Command-line entry point. |
| `/etc/systemd/system/litearm-robot-client.service` | Service unit. |

## 8. Security

- Keep `/etc/litearm/config.local.json` and `client.env` at mode 0600.
- Place the robot host on a trusted network or VPN. The current release connects to the MQTT broker on port 1883.
- Restrict inbound access to TCP 8443 and 8444 to the operator network that uses the video stream.
- Keep the teleoperation record bridge on `127.0.0.1:17449`. Do not expose the bridge port to the network.
- Do not run the client as `root`.
- Do not share diagnostic bundles outside your organization without reviewing their contents.
