English | [简体中文](single-arm-collection.zh-CN.md)

This guide walks a field engineer through the legacy single-arm drag collection mode on a LiteArm robot host: prepare the arm, configure the drag mode, run a zero-gravity recording session from the platform, stop safely, and recover from common problems. It is for sites that still use the single-arm workflow instead of the default isomorphic teleoperation collection mode.

# Single-arm drag collection usage guide

## 1. Prepare the hardware

You need:

- One LiteArm arm, powered and fixed to the bench.
- A LiteGrip gripper when the arm has one. A gripperless arm exposes seven joint fields.
- One `wrist` camera on the end effector, outputting 640×480 at 30 fps. `index_or_path: "auto"` is the default.
- A SocketCAN bus at 1 Mbit/s when a LiteGrip is fitted.
- A physical emergency stop within reach during every powered test.
- The client installed as the `litearm-robot-client` service.
- Inbound TCP 8443 from the operator network when video is used.

Check the host and devices:

```bash
sudo litearm doctor
ls -l /dev/video*
ip -br link show type can
```

The arm normally appears as `/dev/ttyACM0`. The camera selector can move between `/dev/video0` and `/dev/video2`; `auto` re-detects it when an operation connects, and a by-id path is also accepted.

The arm latches an emergency stop at power-on. Stop the service, clear the latch, and restart:

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm reset
sudo systemctl start litearm-robot-client
```

## 2. Configure the drag mode

Run the setup wizard and answer the prompts:

```bash
sudo litearm setup
```

The wizard writes `/etc/litearm/config.local.json` with mode 0600 and the legacy drag-mode defaults:

- `teleop: {"type": "litearm_echo", "passive_recording": true}` records the measured joint poses without sending motor targets.
- `dataset.action_source` is `previous_state`.
- `robot.zero_gravity_on_collection` is `true`.
- One `wrist` camera is configured.

After the safety check, enable the arm and gripper gates:

```bash
sudo litearm setup --enable-motion
```

This also sets `inference.allow_remote_motion=true`. For a collection-only site, set it back to `false` in `/etc/litearm/config.local.json` and restart the service. With a fitted gripper, measure the payload first and pass the values, or answer the prompts.

The wizard enables startup hold and connect enable together. With `robot.enable_on_startup=true`, the arm energizes when the service starts, before the platform connects. Keep the workspace clear and the emergency stop reachable. To enable only on platform connect, set `robot.enable_on_startup=false` and keep `robot.enable_on_connect=true`.

Do not add `collection_robot` or `collection_teleop` to a drag-mode configuration; those sections select the isomorphic teleoperation record mode.

## 3. Start the client

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
litearm logs -f
```

Expected result: `status` reports `active (running)`, and the log shows the MQTT connection and the robot ID.

If startup hold is enabled, the arm becomes energized at this point. Confirm the pose and workspace before you continue. The platform connect step enables the gripper and enters zero gravity.

## 4. Run a platform session

The platform advances the recorder through:

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

1. Connect. The client opens the serial port and the camera, plus the gripper CAN bus when a gripper is fitted, enables the arm and gripper, and enters zero gravity. The arm becomes back-drivable; support it or confirm that it is in a safe pose first.
2. Confirm. The client revalidates the device state and enters `ready`.
3. Start recording. The client enters `recording` and writes frames at `dataset.fps`.
4. Drag the arm through the task. The measured joint poses are the observation; the dataset uses the `previous_state` action rule.
5. Stop recording. The client saves the episode and returns to `ready`. Zero gravity stays active, so you can start the next episode.
6. Disconnect. The client exits zero gravity and performs a controlled hold at the current pose. There is no upstream teleoperation process in this mode.
7. Upload after the session returns to `idle`.

Notes:

- The gripper holds its position during the drag. The echo teleoperation does not produce a gripper action, so a task that needs gripper opening or closing requires another action source.
- Pressing the emergency stop or losing the keepalive latches `EMERGENCY`. Resolve the cause and reset the arm before you reconnect.
- If the dragged pose is outside the soft limits, the controlled hold is skipped and the arm can fall softly. Drag the arm back into range before you disconnect.
- Wait for the `Encoded N video(s)` log after stop recording before you disconnect, stop the service, or upload.
- A successful command response is not proof that the hardware is released.

### Data location

Datasets are written under `dataset.root`, which defaults to `/var/lib/litearm/datasets`:

```text
datasets/<taskDir>/
  meta/info.json
  meta/episodes.jsonl
  data/chunk-000/episode_000000.parquet
  videos/chunk-000/observation.images.wrist/episode_000000.mp4
```

The dataset is LeRobot v2.1 with `observation.state` and `action` as eight values (seven joint radians plus gripper millimetres, or seven values for a gripperless arm), one `wrist` image, `action_source=previous_state`, and `h264` video.

Upload the whole `taskDir` after the session is `idle`. The uploader validates the contract first and rejects an empty dataset with no episode. Use a new `taskDir` when the action rule changes; do not mix `previous_state` and `current_action` records in one dataset.

### Video preview

The client starts one HTTPS WebRTC server for the `wrist` camera and reports it as `left_wrist_camera` on port 8443:

- Allow inbound TCP 8443 and the WebRTC UDP range from the operator network.
- Trust the robot certificate in the browser before you load the video stream.
- The platform may show `head_camera` and `right_wrist_camera` panes without video; this mode has one camera only.

## 5. Stop the client

1. Stop recording and wait for the `Encoded N video(s)` log.
2. Disconnect the platform session. Confirm that zero gravity has exited and the arm holds its pose.
3. Stop the service:

   ```bash
   sudo systemctl stop litearm-robot-client
   litearm status
   ```

**Do not** use `kill -9` on the client. The client keeps zero gravity alive with a 0.04 s keepalive. A forced kill stops the keepalive, the firmware drops to low stiffness within 0.1 s, and an extended arm can fall. Use `litearm stop` or `systemctl stop`.

If the process exits unexpectedly, support the arm or press the physical emergency stop, check `litearm status` and `litearm logs`, then reset and enable the arm before you restart the session.

## 6. Daily maintenance

Stop the service before any arm command; it owns the serial port:

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm state
sudo litearm arm reset
sudo litearm arm home
sudo litearm arm payload 0.6 0 0 0.03
sudo systemctl start litearm-robot-client
```

- `state` is read-only and reports the enable state, mode, joint angles, and payload.
- `reset` clears the emergency and fault latches. Release the physical emergency stop and check the cause first.
- `home` moves to the zero pose and requires support.
- `payload` sets the measured end-effector mass and centre of mass in the flange frame, in metres. The values are RAM-only and are lost on power cycle; reapply them after power-on.

Generate a diagnostic bundle before you contact support:

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

See [Operations](operations.md) for logs, updates, rollback, and backups.

## 7. Common problems

| Symptom | Action |
| --- | --- |
| The client reports `config.local.json` mode is not 0600 | Run `sudo chmod 600 /etc/litearm/config.local.json`. |
| Connect fails because the serial port is busy | Stop the other client or `litearm arm` command. Only one process may own the port. |
| Enable is rejected with `ERR{0x10,0x06}` | The arm is still in the power-on `EMERGENCY` latch. Stop the service, run `sudo litearm arm reset`, then reconnect. |
| The arm does not move or feels soft after connect | Zero gravity is active by design. Drag the arm by hand and check the log for `zero-gravity drag-teach active`. |
| The arm falls slowly after disconnect | The dragged pose was outside the soft limits, so the controlled hold was skipped. Drag it back into range before disconnecting, or stop the service and run `sudo litearm arm home`. |
| The camera cannot be resolved | Check `/dev/video*`, close other camera programs, and run `sudo litearm doctor`. |
| The video pane is black | Allow inbound TCP 8443, trust the robot certificate, and confirm the browser can reach the robot host. |
| The client reconnects every few seconds | Another client uses the same MQTT client ID. Stop the other client. |
| The platform shows an episode but cannot open it | Report the dataset name and error to LiteArm support; validate the local dataset with `meta/info.json` and the Parquet files. |

See [Troubleshooting](troubleshooting.md) for the full symptom table.

## 8. Safety rules

- Keep the physical emergency stop within reach during every powered test. The MQTT stop and the service stop are software stops, not a physical emergency stop.
- Keep a person present while the arm moves. Confirm payload, pose, and workspace before each session.
- Do not use `kill -9` during zero gravity. The arm can fall when the keepalive stops.
- Do not run `litearm arm` commands while the service is connected; the serial port is exclusive.
- Do not disable the arm or write payload parameters to Flash without support. A loaded arm falls when it is disabled.
- Measure the payload for the fitted gripper. Do not copy a value from another arm.
- Do not change `inference.allow_remote_motion` without an accepted remote-inference deployment.

## 9. Daily checklist

- [ ] The workspace is clear, the arm is fixed, and the emergency stop works.
- [ ] `sudo litearm doctor` reports no `FAIL`.
- [ ] The CAN bus is up at 1 Mbit/s when a gripper is fitted.
- [ ] The arm was reset after power-on or an emergency stop.
- [ ] The payload matches the fitted gripper.
- [ ] The client is online on the platform.
- [ ] The first session saves an episode and encodes the video.
- [ ] The session is disconnected before the service stops or uploads.
- [ ] `litearm logs` has no control-loop error or action timeout.

## 10. Related documents

- [Data collection usage guide](data-collection.md): default isomorphic teleoperation collection.
- [Deployment guide](deployment.md): install the client and start the service.
- [Configuration reference](configuration.md): all fields, including the drag-mode defaults.
- [Operations](operations.md): logs, diagnostics, updates, and backups.
- [Troubleshooting](troubleshooting.md): symptom, cause, and action.
- [Safety](safety.md): physical safety and motion acceptance.
