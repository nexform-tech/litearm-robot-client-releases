English | [简体中文](migration-0.4-to-0.5.zh-CN.md)

This guide moves an existing LiteArm Robot Client host from 0.4.x to 0.5.0 and prepares the default isomorphic teleoperation record mode before the arms are connected. It is for field engineers and integrators who already have a working 0.4.x installation and now need teleop data collection.

# Migrating to 0.5.0 teleop collection

## 1. Scope

Use this guide when all of the following are true:

- The host runs a 0.4.x client package and a service unit named `litearm-robot-client`.
- The target workflow is the default isomorphic teleop record mode, not the legacy single-arm drag mode.
- The host will later connect a leader arm, a follower arm, two grippers on separate CAN buses, and `wrist` and `front` cameras.

Do not use this guide to install a new host from scratch. Follow the [deployment guide](deployment.md) first, then return here for the collection mode.

## 2. What changes in 0.5.0

| Area | 0.4.x default | 0.5.0 teleop collection |
| --- | --- | --- |
| Collection selection | `teleop: {type: litearm_echo}` | `collection_robot` and `collection_teleop` |
| Action source | `dataset.action_source=previous_state` | `dataset.action_source=current_action` |
| Cameras | `wrist` only | `wrist` and `front`, both explicit |
| Arm ownership | Client may enable and move the arm | Upstream teleop owns both arms; client is read-only |
| Motion gates | Wizard may enable them | `robot.enable_on_startup=false` and `enable_on_connect=false` |
| Record source | Local echo teleoperator | Bridge on `127.0.0.1:17449` |
| Pinned code | Package only | Reference checkout commit `316355c` and teleop commit `975e337` |
| Dataset rule | Previous state as action | Leader target as action; follower state as observation |

The client never opens the follower CDC port or a gripper CAN bus in this mode. It records the bridge stream, the two cameras, and the v2.1 dataset.

## 3. Pre-hardware work completed

On 2026-12-09 the preparation host was checked without arms, cameras, or CAN. The record below separates verified results from steps that require the target host.

| Check | Result |
| --- | --- |
| Preparation host | Ubuntu 22.04.5 LTS, x86_64, 407 GiB free on `/` |
| Installed client | 0.4.0; service enabled but restarting because `/etc/litearm/config.local.json` was absent |
| Preparation-host service | Stopped after the check; still enabled because disabling required interactive authentication |
| 0.4.0 collection support | Not present: the installed package has no `collection_robot` or `collection_teleop` |
| Latest release | v0.5.0, asset `litearm-robot-client-0.5.0-linux-x86_64-py311.tar.gz`, 465,514,058 bytes |
| Release digest from GitHub API | `sha256:42a1db7acf906524b08e0528deb87d0da92ebf83b4431b5f9dc5b08a19a1e574` |
| Feature source | `litearm-adb-integration` commit `311a042` (v0.5.0) |
| Official example config | `examples/litearm-teleop-record.json` decoded with the 0.5.0 schema |
| Configuration tests | 8 passed in `test_teleop_record_collection.py` |
| Reference commit | `316355cc17ad9a7dc6084a6ce4fff18989d26866` exists and contains `_hardware/record/source.py` |
| Teleop commit | `975e337f30ee6a390079f1e88e8c0c26d72c0405` exists; the bridge rejects other upstream revisions |
| Reference marker | The pinned commit has no `REFERENCE_COMMIT` file; stage with the script or keep `.git` |
| Created assets | `scripts/teleop-collection.example.json`, `scripts/preflight-teleop-host.sh`, `scripts/stage-teleop-reference.sh` |

The preparation host did not install 0.5.0 or resolve any device. It stopped the unconfigured 0.4.0 service; disabling the unit required interactive authentication, so the migration steps below still include `systemctl disable`.

## 4. Before you start

Prepare:

- Physical access to the target host and the robot, with the physical emergency stop within reach.
- The 0.5.0 release package and `SHA256SUMS`, or the private download URL from LiteArm support.
- The pinned `lerobot_robot_litearm` checkout. Confirm commit `316355cc17ad9a7dc6084a6ce4fff18989d26866`.
- The pinned `litearm-teleop-isomorphic` checkout. Confirm commit `975e337f30ee6a390079f1e88e8c0c26d72c0405`.
- Device registration values: device ID, MQTT host, port, username, and password.
- Measured LiteGrip calibration and payload values for the follower.
- At least 20 GiB free on the dataset filesystem.

Record the current state before changing anything:

```bash
litearm version
systemctl is-active litearm-robot-client
if [[ -f /etc/litearm/config.local.json ]]; then
  sudo cp -a /etc/litearm/config.local.json "/root/config.local.json.0.4.x.$(date +%Y%m%d)"
fi
```

If the service is in a restart loop, stop it first:

```bash
sudo systemctl disable --now litearm-robot-client
```

## 5. Migration procedure

### 5.1 Stop the old service and back up

```bash
sudo systemctl disable --now litearm-robot-client
if [[ -f /etc/litearm/config.local.json ]]; then
  sudo cp -a /etc/litearm/config.local.json /root/config.local.json.0.4.x
fi
if [[ -d /var/lib/litearm/calibration ]]; then
  sudo cp -a /var/lib/litearm/calibration /root/litearm-calibration.0.4.x
fi
```

Keep existing datasets in place. Do not delete `taskDir` directories from earlier drag-mode sessions; the 0.5.0 collection mode must use a new `taskDir`.

### 5.2 Install host packages

```bash
sudo apt-get update
sudo apt-get install -y ffmpeg curl libgl1 can-utils
if apt-cache show libglib2.0-0t64 >/dev/null 2>&1; then
  sudo apt-get install -y libglib2.0-0t64
else
  sudo apt-get install -y libglib2.0-0
fi
```

`can-utils` is only needed when a LiteGrip gripper is fitted. Ubuntu 24.04 and later use `libglib2.0-0t64`.

### 5.3 Upgrade the client to 0.5.0

```bash
sudo litearm update --version 0.5.0
litearm version
```

The upgrade installs the new version beside the old one, switches `/opt/litearm-robot-client/current`, and restarts the service. The service may fail until the new configuration is installed; that is expected.

If you downloaded the package manually, verify it before installing:

```bash
grep "litearm-robot-client-0.5.0-linux-x86_64-py311.tar.gz" SHA256SUMS | sha256sum -c -
```

If the release channel is private, set `LITEARM_RELEASE_TOKEN` in `/etc/litearm/client.env` before upgrading.

### 5.4 Stage the pinned reference checkout

From a machine that has a `lerobot_robot_litearm` checkout containing the pinned commit, copy this repository's `scripts/` directory to the target host, then run:

```bash
sudo ./scripts/stage-teleop-reference.sh \
  --source /path/to/lerobot_robot_litearm
```

The script exports commit `316355c`, writes `/opt/litearm/reference/lerobot_robot_litearm/REFERENCE_COMMIT`, and does not modify the source checkout. The default destination is exactly the path in the example configuration.

If the target host must fetch the checkout itself:

```bash
git clone https://github.com/nexform-tech/lerobot_robot_litearm.git /tmp/lerobot_robot_litearm
git -C /tmp/lerobot_robot_litearm checkout 316355cc17ad9a7dc6084a6ce4fff18989d26866
sudo ./scripts/stage-teleop-reference.sh --source /tmp/lerobot_robot_litearm
rm -rf /tmp/lerobot_robot_litearm
```

Do not install this package into the client virtualenv. The client imports the record layer from the staged tree and verifies the commit before use.

### 5.5 Prepare the upstream teleop environment

The bridge runs in a separate Python 3.10 environment. Do not install it into the client virtualenv; both distributions provide a `litegrip` package, and one can shadow the other.

```bash
python3.10 -m venv /opt/litearm-teleop/.venv
/opt/litearm-teleop/.venv/bin/pip install \
  'liteteleop @ git+https://github.com/nexform-tech/litearm-teleop-isomorphic.git@975e337f30ee6a390079f1e88e8c0c26d72c0405'
/opt/litearm-teleop/.venv/bin/pip check
```

Confirm the installed revision:

```bash
/opt/litearm-teleop/.venv/bin/python - <<'PY'
import json
from importlib.metadata import distribution

print(json.loads(distribution("liteteleop").read_text("direct_url.json"))["vcs_info"]["commit_id"])
PY
```

The output must be `975e337f30ee6a390079f1e88e8c0c26d72c0405`. Keep the bridge launcher from the pinned reference checkout at `tools/teleop_record_bridge.py`.

### 5.6 Install the collection configuration

Start from the template in this repository:

```bash
sudo install -m 0600 -o litearm -g litearm \
  scripts/teleop-collection.example.json /etc/litearm/config.local.json
sudoedit /etc/litearm/config.local.json
```

Replace every `REPLACE_WITH_*` value. Keep these rules:

- `robot.id` equals `mqtt.robot_id`.
- `robot.enable_on_startup=false` and `robot.enable_on_connect=false`.
- `robot.zero_gravity_on_collection=false`.
- `collection_robot` and `collection_teleop` use identical record source fields.
- `dataset.action_source=current_action` and `dataset.vcodec=h264`.
- `collection_robot.cameras` contains exactly `wrist` and `front`, with distinct by-id selectors at 640x480 and 30 fps.
- `reference_commit` is `316355cc17ad9a7dc6084a6ce4fff18989d26866`.
- `record_host=127.0.0.1` and `record_port=17449`, unless the bridge is intentionally remote.
- `require_gripper=true` for the 8-D acceptance target.
- `inference.allow_remote_motion=false`.

Do not run `litearm setup` after installing this file. The wizard rewrites the legacy drag-mode defaults and the combined configuration fails validation. If you need the wizard for MQTT values, run it first, then install the prepared file over the result.

### 5.7 Run pre-hardware validation

```bash
sudo ./scripts/preflight-teleop-host.sh
```

Expected before hardware:

- `PASS` for the client version, schema decode, pinned reference commit, two camera selectors, and source parity.
- `WARN` for missing `/dev/ttyACM*`, `/dev/v4l/by-id`, CAN interfaces, bridge port `17449`, calibration, and dataset root.
- No `FAIL`. A remaining `FAIL` means the configuration or the staged reference is not ready.

`litearm doctor` performs the same configuration decode plus device and connectivity checks. Before hardware it will report the missing devices; use the preflight result to separate configuration problems from missing hardware.

### 5.8 Hardware-day order

1. Connect both arms and both cameras. Confirm the follower CDC path and camera by-id selectors.
2. Bring up the gripper CAN buses. Use the bus names from the deployment record; the example assigns `can0` to the follower and `can1` to the leader:

   ```bash
   sudo ip link set can0 up type can bitrate 1000000
   sudo ip link set can1 up type can bitrate 1000000
   ```

3. Start the leader process in the teleop environment. Replace the CDC path and CAN name with the values from the deployment record:

   ```bash
   /opt/litearm-teleop/.venv/bin/python -m liteteleop \
     --role master --cdc /dev/serial/by-id/usb-LiteArm_LEADER-if00 --gcan can1
   ```

4. On the follower host, run the bridge from the pinned reference checkout root. Replace the CDC path and `LEADER_HOST`:

   ```bash
   cd /path/to/lerobot_robot_litearm
   TELEOP_PY=/opt/litearm-teleop/.venv/bin/python
   env -u PYTHONPATH -u LD_LIBRARY_PATH "$TELEOP_PY" \
     tools/teleop_record_bridge.py \
     --cdc /dev/serial/by-id/usb-LiteArm_FOLLOWER-if00 \
     --peer LEADER_HOST --jport 17447 --arm-id armA --record-port 17449
   ```

5. In the follower GUI, connect, set the payload, enable, start teleoperation, and confirm stable following.
6. Run `sudo litearm doctor` and fix every `FAIL`.
7. Start the client:

   ```bash
   sudo systemctl enable --now litearm-robot-client
   litearm status
   litearm logs -f
   ```

8. Run a short platform session before collecting a full dataset.

### 5.9 Platform session

The platform drives the recorder through:

```text
teleop.connect -> teleop.confirm_connection -> teleop.start_recording
-> operate -> teleop.stop_recording -> teleop.disconnect -> teleop.upload
```

Wait for the `Encoded N video(s)` log after `teleop.stop_recording` before disconnecting or uploading. The session flow, video panes, and common problems are in the [data collection usage guide](data-collection.md); the full configuration example is in the [configuration reference](configuration.md#full-collection-example).

### 5.10 Rollback

If the host must return to the previous release:

```bash
sudo systemctl disable --now litearm-robot-client
sudo litearm rollback
litearm version
sudo cp -a /root/config.local.json.0.4.x /etc/litearm/config.local.json
sudo systemctl start litearm-robot-client
```

Rollback restores the previous installed package and keeps `/etc/litearm` and `/var/lib/litearm`. Datasets recorded with `current_action` are not compatible with the 0.4.x drag mode; keep them archived and do not reuse the same `taskDir` after rollback.

## 6. Migration checklist

- [ ] 0.5.0 installed and `litearm version` reports it.
- [ ] The old service is disabled and the old configuration is backed up.
- [ ] The pinned reference commit is staged at `/opt/litearm/reference/lerobot_robot_litearm`.
- [ ] The teleop environment reports upstream commit `975e337`.
- [ ] No `REPLACE_WITH_*` values remain in `/etc/litearm/config.local.json`.
- [ ] `preflight-teleop-host.sh` reports no `FAIL`.
- [ ] Both cameras use distinct explicit selectors.
- [ ] The bridge listens on `127.0.0.1:17449` before `teleop.connect`.
- [ ] The first platform session saves an episode and encodes both videos.
- [ ] The emergency stop is reachable during every powered test.

## 7. Migration-specific failures

| Symptom | Cause | Action |
| --- | --- | --- |
| Service restarts every few seconds | Configuration missing or invalid | Run `litearm logs`; decode with `preflight-teleop-host.sh` |
| `Unknown field collection_robot` or decode error | Client is still 0.4.x | Upgrade to 0.5.0 |
| `reference plugin commit mismatch` | Wrong checkout or missing `REFERENCE_COMMIT` | Re-run `stage-teleop-reference.sh` |
| `cannot determine the reference commit` | Copy without `.git` or marker | Add `REFERENCE_COMMIT` with the pinned SHA |
| `teleop.connect` returns 400 | Bridge not running or frames stale | Start the bridge after stable following; check `127.0.0.1:17449` |
| Log reports upstream SHA mismatch | Teleop is not `975e337` | Reinstall the pinned teleop revision |
| `litearm setup` breaks the config | Wizard rewrote drag-mode defaults | Restore the prepared file; do not rerun the wizard |
| Dataset upload rejected | Wrong `action_source`, camera, codec, or an empty dataset | Use a new `taskDir`, `current_action`, two cameras, and `h264`; record at least one episode before upload |
| `ffmpeg encoding failed` | No system `ffmpeg` on the service path | Install the system package and restart |

## 8. Related documents

- [Data collection usage guide](data-collection.md): session flow, data location, video, and common problems.
- [Single-arm drag collection](single-arm-collection.md): legacy zero-gravity drag mode.
- [Configuration reference](configuration.md): all client fields.
- [Deployment guide](deployment.md): installation and first platform check.
- [Troubleshooting](troubleshooting.md): symptom-to-action tables.
- [Safety](safety.md): physical limits and acceptance checks.
