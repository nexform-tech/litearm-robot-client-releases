English | [简体中文](single-arm-collection.zh-CN.md)

This guide walks a field engineer through the single-arm zero-gravity drag mode on a LiteArm robot host: prepare the arm, configure the drag mode, record from the platform with a compliant gripper, stop safely, and recover from the two field failures where zero gravity does not start or the gripper feels stiff. It is for sites that use the single-arm workflow instead of the default isomorphic teleoperation collection mode.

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

Then open `/etc/litearm/config.local.json` and verify these values. Merge them
by hand when the wizard wrote a different combination.

```json
{
  "teleop": {"type": "litearm_echo", "passive_recording": false},
  "robot": {
    "gripper_present": true,
    "zero_gravity_on_collection": true,
    "enable_on_connect": true,
    "gripper_enable_on_connect": false,
    "enable_on_startup": false,
    "gripper_channel": "can0",
    "gripper_calibration_path": "/var/lib/litearm/calibration/litegrip.json"
  },
  "dataset": {"action_source": "next_state"}
}
```

| Field | Value | Why |
| --- | --- | --- |
| `teleop.passive_recording` | `false` | `litearm_echo` rejects `passive_recording=true` together with `enable_on_connect=true`. With `true`, the platform connect fails with `passive_recording requires robot.enable_on_connect=false`, and zero gravity never starts. |
| `robot.zero_gravity_on_collection` | `true` | Uses firmware ZERO_G instead of the host position loop during collection. |
| `robot.enable_on_connect` | `true` | Runs the enable step when the platform connects. Without it, ZERO_G never starts during the session. |
| `robot.gripper_enable_on_connect` | `false` | Keeps the fitted gripper enabled but compliant: it streams zero torque and you can open and close the jaws by hand. `true` runs the position servo, and the jaws resist your hand. |
| `robot.enable_on_startup` | `false` | Optional. Set it to `true` only with measured `startup_payload_mass_kg` and `startup_payload_com_m`. It enables the arm at service start and holds the pose; the platform connect then enters ZERO_G. |
| `dataset.action_source` | `next_state` | Single-arm default. Each frame is labeled with the next successfully recorded state; the last frame uses its own state. Use a new `taskDir` when the rule changes. |

The setup wizard in some builds writes `passive_recording=true` and
`action_source=previous_state` for the older drag workflow. Replace both values
with the table above when you use zero gravity.

With a fitted gripper, measure the payload first and apply it before you enable
motion:

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm payload 0.6 0 0 0.03
sudo systemctl start litearm-robot-client
```

Replace the sample mass and centre of mass with the measured values for your
end effector. The values are RAM-only and are lost on power cycle.

`gripper_enable_on_connect=false` is accepted only together with
`zero_gravity_on_collection=true`. In every other mode, the arm and gripper
connect switches must be equal.

Do not add `collection_robot` or `collection_teleop` to a drag-mode configuration; those sections select the isomorphic teleoperation record mode. After a configuration change, restart the service. `sudo litearm doctor` must not report a `configuration decode` failure.

## 3. Start the client

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
litearm logs -f
```

Expected result: `status` reports `active (running)`, and the log shows the MQTT connection and the robot ID.

On platform connect, the log shows:

```text
LiteArm zero-gravity drag-teach active (keepalive 0.040 s)
LiteGrip free mode active: streaming zero torque at 200 Hz; the jaws move by hand
```

If startup hold is enabled, the arm becomes energized at service start instead of at connect. Confirm the pose and workspace before you continue.

## 4. Run a platform session

The platform advances the recorder through:

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

1. Connect. The client opens the serial port and the camera, plus the gripper CAN bus when a gripper is fitted, enables the arm, and enters zero gravity. A fitted gripper enters compliant free mode. Support the arm or confirm that it is in a safe pose first.
2. Confirm. The client revalidates the device state and enters `ready`.
3. Start recording. The client enters `recording` and writes frames at `dataset.fps`.
4. Drag the arm through the task and open or close the jaws by hand. The measured joint poses and gripper opening are the observation. The dataset uses the `next_state` action rule.
5. Stop recording. The client saves the episode and returns to `ready`. Zero gravity stays active, so you can start the next episode.
6. Disconnect. The client exits zero gravity and performs a controlled hold at the current pose. There is no upstream teleoperation process in this mode.
7. Upload after the session returns to `idle`.

Notes:

- In compliant free mode the jaws are limp: you can open and close them by hand, and `gripper.pos` records the measured opening. If the jaws hold their position and resist your hand, `gripper_enable_on_connect` is still `true`.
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

The dataset is LeRobot v2.1 with `observation.state` and `action` as eight values (seven joint radians plus gripper millimetres, or seven values for a gripperless arm), one `wrist` image, `action_source=next_state`, and `h264` video. Each frame takes the next successfully recorded state as its action; the last frame uses its own state.

Upload the whole `taskDir` after the session is `idle`. The uploader validates the contract first and rejects an empty dataset with no episode. Use a new `taskDir` when the action rule changes; do not mix `next_state`, `previous_state`, and `current_action` records in one dataset.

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
| Connect returns `passive_recording requires robot.enable_on_connect=false` | `teleop.passive_recording` is still `true`. Set it to `false` and restart the service. |
| Connect succeeds but the arm holds its pose instead of floating | `robot.zero_gravity_on_collection` or `robot.enable_on_connect` is `false`, or the service was not restarted after the edit. Set both to `true` and restart. |
| The log has no `zero-gravity drag-teach active` line | The enable step did not run. Check both switches above and confirm the platform connect succeeded. |
| `LiteArm firmware is in ZERO_G ... will not exit it implicitly` | An earlier session left ZERO_G. Set `robot.zero_gravity_on_collection=true` to adopt it deliberately, or reset the arm from a maintenance session, then reconnect. |
| The gripper feels stiff and cannot be opened by hand | `robot.gripper_enable_on_connect` is probably `true`, so the position servo holds the jaws. Set it to `false` in zero-gravity mode. A disabled motor is not freely back-drivable either; the client must run the compliant zero-torque mode. Check the log for `LiteGrip free mode active`. |
| The gripper is still stiff with free mode active | Check for a reported LiteGrip fault or over-temperature. If neither appears, the remaining resistance is the geartrain; free mode removes commanded torque, not mechanical friction. |
| The client reports `config.local.json` mode is not 0600 | Run `sudo chmod 600 /etc/litearm/config.local.json`. |
| Connect fails because the serial port is busy | Stop the other client or `litearm arm` command. Only one process may own the port. |
| Enable is rejected with `ERR{0x10,0x06}` | The arm is still in the power-on `EMERGENCY` latch. Stop the service, run `sudo litearm arm reset`, then reconnect. |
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
- A compliant gripper is still powered. It streams zero torque and keeps its fault and temperature protection. Do not disable the motor to make the jaws move more freely; a disabled LiteGrip is harder to back-drive.
- Measure the payload for the fitted gripper. Do not copy a value from another arm.
- Do not change `inference.allow_remote_motion` without an accepted remote-inference deployment.

## 9. Daily checklist

- [ ] The workspace is clear, the arm is fixed, and the emergency stop works.
- [ ] `sudo litearm doctor` reports no `FAIL`.
- [ ] The CAN bus is up at 1 Mbit/s when a gripper is fitted.
- [ ] The arm was reset after power-on or an emergency stop.
- [ ] The payload matches the fitted gripper.
- [ ] `teleop.passive_recording=false`, `zero_gravity_on_collection=true`, and `enable_on_connect=true`.
- [ ] `gripper_enable_on_connect=false` when the jaws must move by hand.
- [ ] The client is online on the platform.
- [ ] The first session shows both the ZERO_G and the gripper free-mode log lines.
- [ ] The first session saves an episode and encodes the video.
- [ ] The session is disconnected before the service stops or uploads.

## 10. Related documents

- [Data collection usage guide](data-collection.md): the default isomorphic teleoperation collection mode.
- [Deployment guide](deployment.md): install the client and start the service.
- [Configuration reference](configuration.md): all fields, including the drag-mode values.
- [Operations](operations.md): logs, diagnostics, updates, and backups.
- [Troubleshooting](troubleshooting.md): symptom, cause, and action.
- [Safety](safety.md): physical safety and motion acceptance.
