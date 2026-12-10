English | [简体中文](data-collection.zh-CN.md)

This guide walks a field engineer through a complete isomorphic teleoperation collection session on a LiteArm robot host: prepare the hardware, start the upstream teleoperation and the client, run platform sessions, stop safely, and recover from common problems. Install and configure the client with the deployment and configuration guides before you use it.

# Data collection usage guide

## 1. Prepare the hardware

You need:

- A leader arm and a follower arm, powered and fixed to the bench.
- A LiteGrip on the follower, with measured payload mass and centre of mass.
- A `wrist` camera on the end effector and a `front` camera with a fixed view. Both must output 640×480 at 30 fps.
- Two SocketCAN buses, one per gripper, at 1 Mbit/s.
- A physical emergency stop within reach during every powered test.
- The client installed as the `litearm-robot-client` service.
- Inbound TCP 8443 and 8444 from the operator network when video is used.
- Loopback port 17449 free on the follower host.

In this mode, the upstream `litearm-teleop-isomorphic` process is the only writer of both arms and both grippers. The client is read-only: it does not open the follower CDC port or a gripper CAN bus, and it does not send motion targets during collection. The client owns the `wrist` and `front` cameras, the MQTT session, the v2.1 dataset, video encoding, and upload.

Before you start, check the devices:

```bash
sudo litearm doctor
ls -l /dev/video*
ip -br link show type can
```

`litearm doctor` checks the serial port, cameras, CAN interfaces, MQTT connection, and the collection configuration. Fix every `FAIL` before you continue.

Match the follower CDC path and the camera selectors to the deployment record. Do not use `/dev/ttyACM*` numbering to decide which arm is the leader; it changes across replugs.

## 2. Configure the collection mode

The default collection mode is the isomorphic teleoperation record mode. `litearm setup` writes the legacy drag-mode defaults and does not create the collection sections. Install the prepared configuration instead:

- `collection_robot` and `collection_teleop` are set together and carry identical record-source fields.
- `dataset.action_source` is `current_action`.
- `robot.enable_on_startup` is `false`.
- Both cameras use explicit, distinct selectors at 640×480 and 30 fps.
- `inference.allow_remote_motion` is `false`.

Install the prepared file at `/etc/litearm/config.local.json` with mode 0600 and owner `litearm`. If you still need the wizard for MQTT values, run it first and install the file over the result.

**Do not** rerun `litearm setup` after installing this configuration. The wizard rewrites the drag-mode defaults and the combined configuration fails validation.

The [configuration reference](configuration.md#full-collection-example) has the full example and the record source field table.

## 3. Start the upstream teleoperation and the client

1. Power both arms, bring up both CAN buses, and confirm the follower CDC path and the camera selectors.
2. Start the upstream master and follower GUI at the pinned revision. The [migration guide](migration-0.4-to-0.5.md) lists the exact `lerobot_robot_litearm` and `litearm-teleop-isomorphic` commits. Confirm stable following and the follower payload before you continue.
3. Start the recording bridge on the follower host from the pinned `lerobot_robot_litearm` checkout:

   ```bash
   cd /path/to/lerobot_robot_litearm
   TELEOP_PY=/opt/litearm-teleop/.venv/bin/python
   env -u PYTHONPATH -u LD_LIBRARY_PATH "$TELEOP_PY" \
     tools/teleop_record_bridge.py \
     --cdc /dev/serial/by-id/usb-LiteArm_FOLLOWER-if00 \
     --peer LEADER_HOST --jport 17447 --arm-id armA --record-port 17449
   ```

   Use the `arm_id` and Zenoh port from the deployment record on both hosts.

4. Start the client service and confirm it is online:

   ```bash
   sudo systemctl enable --now litearm-robot-client
   litearm status
   litearm logs -f
   ```

   The log shows the MQTT connection and the robot ID. The client does not open the follower CDC port in this mode; it subscribes to the bridge.

The client does not start, enable, or stop the upstream GUI. Keep that lifecycle with the operator.

## 4. Run a platform session

The platform advances the recorder through:

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

1. Connect. The client initializes the v2.1 dataset, opens both cameras, connects the bridge, and enters `unconfirmed`. A missing or stale bridge returns 400.
2. Confirm. The client revalidates the latest bridge frame and enters `ready`.
3. Start recording. The client creates the episode buffer and enters `recording`.
4. Operate the leader. The client writes one frame at `dataset.fps` from the follower state and the leader target.
5. Stop recording. The client saves the episode and returns to `ready`.
6. Disconnect. The client saves an active episode, drains video encoding, closes the cameras and source, and returns to `idle`. It does not stop the upstream teleoperation.
7. Upload after the session returns to `idle`.

Notes:

- Use a new `taskDir` for every dataset. Do not mix `current_action`, `previous_state`, and `next_state` records in one dataset.
- Wait for the `Encoded N video(s)` log after stop recording before you disconnect, stop the service, or upload.
- If the bridge turns stale or faults, the recorder discards the in-progress episode and returns to `idle`. Resolve the bridge state, disconnect, and reconnect.
- A successful command response is not proof that the hardware is released.

### Data location

Datasets are written under `dataset.root`, which defaults to `/var/lib/litearm/datasets`:

```text
datasets/<taskDir>/
  meta/info.json
  meta/episodes.jsonl
  data/chunk-000/episode_000000.parquet
  videos/chunk-000/observation.images.wrist/episode_000000.mp4
  videos/chunk-000/observation.images.front/episode_000000.mp4
```

The dataset is LeRobot v2.1. It stores `observation.state` and `action` as eight values (seven joint radians plus gripper millimetres), the `wrist` and `front` images, `action_source=current_action`, and `h264` video. The arm action is the leader's published request, not the follower's accepted target.

Upload the whole `taskDir` after the session is `idle`. The uploader validates the contract first and rejects an empty dataset with no episode.

### Video preview

The client starts one HTTPS WebRTC server per camera. The default platform mapping is:

| Local camera | Platform pane | Port |
| --- | --- | --- |
| `wrist` | `left_wrist_camera` | 8443 |
| `front` | `head_camera` | 8444 |

- Allow inbound TCP 8443 and 8444 and the WebRTC UDP range from the operator network.
- Trust the robot certificate in the browser before you load the video stream.
- Frames are available only after the platform connects the session; the recorder owns the cameras.

## 5. Stop the client

1. Stop recording and wait for the `Encoded N video(s)` log.
2. Disconnect the platform session.
3. Stop the service:

   ```bash
   sudo systemctl stop litearm-robot-client
   litearm status
   ```

**Do not** use `kill -9` on the client. A forced stop can lose queued video and an in-progress episode; in direct mode it can also drop the controlled hold. Use `litearm stop` or `systemctl stop`.

If the process exits unexpectedly, keep clear of the arms, press the physical emergency stop if needed, and check `litearm status` and `litearm logs`. Resolve the fault through the upstream workflow before you restart the session.

## 6. Daily maintenance

In the collection mode, enable, reset, and home the arms through the upstream GUI. The client does not own the arm.

For a direct deployment, stop the service before any `litearm arm` command; it owns the serial port:

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm state
sudo litearm arm reset
sudo litearm arm home
sudo litearm arm payload 0.6 0 0 0.03
sudo systemctl start litearm-robot-client
```

- `state` is read-only.
- `reset` clears the emergency and fault latches. Release the physical emergency stop and check the cause first.
- `home` moves to the zero pose and requires support.
- `payload` sets the measured end-effector mass and centre of mass in the flange frame.

Generate a diagnostic bundle before you contact support:

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

See [Operations](operations.md) for logs, updates, rollback, and backups.

## 7. Common problems

| Symptom | Action |
| --- | --- |
| `teleop.connect` returns 400 and the log says the record stream is not ready | Start the upstream teleoperation and bridge, confirm stable following, then retry. |
| `teleop.connect` returns 400 after about 10 s | The bridge latched an interruption. Read the reason in the log; restart the bridge and upstream teleoperation. |
| The log reports an upstream SHA mismatch | Restart the upstream process at the pinned revision and restart the bridge. |
| The log reports a reference commit mismatch | Point `reference_root` at the pinned checkout and restart the service. |
| The episode is discarded during recording | Bridge stale, follower fault, watchdog, or invalid gripper. Resolve the bridge state, disconnect, then reconnect. |
| `teleop.upload` returns 409 | Disconnect the session, wait for `idle`, then upload. |
| Upload fails with `Dataset validation failed` | The dataset has no episode, no `meta/info.json`, or zero frames. Record a complete episode and retry. |
| The camera cannot be resolved | Check `/dev/video*`, close other camera programs, and run `sudo litearm doctor`. |
| The client reconnects every few seconds | Another client uses the same MQTT client ID. Stop the other client. |

See [Troubleshooting](troubleshooting.md) for the full symptom table and the latched bridge reasons.

## 8. Safety rules

- Keep the physical emergency stop within reach during every powered test. The MQTT stop and the service stop are software stops, not a physical emergency stop.
- Keep a person present while the arms move. Confirm payload, pose, and workspace before each session.
- Enable, start, and stop the arms through the upstream GUI. Do not kill the upstream process to stop a session.
- The upstream teleoperation and the client must use the same physical gripper calibration.
- Do not start remote inference while the bridge is listening. Collection and inference are mutually exclusive.
- Do not treat the dataset action as measured follower motion; the arm action is the leader's published request.

## 9. Daily checklist

- [ ] The workspace is clear, the arms are fixed, and the emergency stop works.
- [ ] `sudo litearm doctor` reports no `FAIL`.
- [ ] Both CAN buses are up at 1 Mbit/s.
- [ ] The follower payload matches the fitted gripper.
- [ ] The upstream teleoperation follows stably.
- [ ] The bridge listens on `127.0.0.1:17449`.
- [ ] The client is online on the platform.
- [ ] The first session saves an episode and encodes both videos.
- [ ] The session is disconnected before the service stops or uploads.

## 10. Related documents

- [Single-arm drag collection](single-arm-collection.md): legacy zero-gravity drag mode.
- [Deployment guide](deployment.md): install the client and start the service.
- [Configuration reference](configuration.md): all fields and the full collection example.
- [Operations](operations.md): logs, diagnostics, updates, and backups.
- [Troubleshooting](troubleshooting.md): symptom, cause, and action.
- [Safety](safety.md): physical safety and motion acceptance.
