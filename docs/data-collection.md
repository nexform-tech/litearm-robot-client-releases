English | [简体中文](data-collection.zh-CN.md)

This guide explains how LiteArm Robot Client records data from an upstream
isomorphic teleoperation process through LiteArm platform commands; it is for
field engineers who prepare the teleoperation host and run collection sessions.

# Data collection

## 1. How the mode works

The default collection mode records an upstream
`litearm-teleop-isomorphic` process.

- The upstream process owns the leader arm, the follower arm, both gripper CAN
  buses, alignment, travel limits, and the servo loops. It is the only writer
  of both arms and both grippers.
- The client is read-only. It does not open the follower CDC port or a gripper
  CAN bus, and it does not send motion targets during collection.
- The client owns the `wrist` and `front` cameras, the MQTT session, the v2.1
  dataset, background video encoding, and upload.

```text
leader host                        follower host
┌──────────────────────┐           ┌──────────────────────────────────────┐
│ liteteleop master    │  zenoh    │ liteteleop follower GUI              │
│ leader zero gravity  │─17447────►│ follower tracking + gripper CAN      │
└──────────────────────┘           │ + tools/teleop_record_bridge.py      │
                                   │   JSON on 127.0.0.1:17449            │
                                   └───────────────┬──────────────────────┘
                                                   │ record_status / record_info
                                                   ▼
                                   ┌──────────────────────────────────────┐
                                   │ litearm-robot-client                 │
                                   │ MQTT + cameras + v2.1 dataset        │
                                   │ + upload + video                     │
                                   └──────────────────────────────────────┘
```

The bridge publishes one paired frame: the latest leader target already
received when the follower feedback arrives. Both timestamps are local
monotonic receipt times on the follower host, so the source requires
`assume_same_clock=true`.

The legacy single-arm drag mode (`litearm_echo` with
`teleop.passive_recording=true`) remains available. It is not the default; see
the [configuration reference](configuration.md#7-collection-and-video-fields).

### Pinned versions

| Component | Version |
| --- | --- |
| `lerobot_robot_litearm` reference checkout | commit `316355cc17ad9a7dc6084a6ce4fff18989d26866` |
| `litearm-teleop-isomorphic` | commit `975e337f30ee6a390079f1e88e8c0c26d72c0405` |
| Client LeRobot | `0.3.3` |

The client verifies the reference checkout commit before loading the record
layer, and it verifies `record_info.upstream_sha` against the teleop commit
before it accepts the stream. A mismatch fails `teleop.connect` with a clear
error instead of mixing bridge semantics.

The pinned reference checkout and the upstream teleoperation environment are
part of the teleoperation deployment, not the client package. Ask LiteArm
support for the exact checkout if it is not on the host.

## 2. Prepare the hardware

You need:

- A leader arm and a follower arm, both powered and fixed to the bench.
- A LiteGrip on the follower, with measured payload mass and centre of mass.
- A `wrist` camera on the end effector and a `front` camera with a fixed view.
  Both must output 640×480 at 30 fps.
- Two separate SocketCAN buses, one for each gripper, at 1 Mbit/s.
- A physical emergency stop within reach during every powered test.
- The client installed under `/opt/litearm-robot-client` with the
  `litearm-robot-client` service.
- Inbound TCP 8443 and 8444 from the operator network when video is used.
- Loopback port 17449 free on the follower host.

Verify the devices before starting the teleoperation:

```bash
for d in /dev/ttyACM*; do
  printf "%s -> " "$d"
  udevadm info -q property -n "$d" | grep '^ID_SERIAL='
done

ls -l /dev/v4l/by-id/
ip -br link show type can
```

The CDC serial number and the camera selectors must match the roles in the
deployment record. `/dev/ttyACM*` numbering changes across replugs, so do not
use it to decide which arm is the leader.

## 3. Configure the client

`litearm setup` writes the single-camera drag-mode defaults
(`teleop=litearm_echo` and `dataset.action_source=previous_state`). It does not
create the teleop record mode. Add the `collection_robot` and
`collection_teleop` sections manually, remove the `teleop` section or set it to
`null`, then run `litearm doctor` before starting the service.

**Do not** rerun `litearm setup` on a teleop record configuration. The wizard
rewrites the drag-mode defaults, and the resulting combination fails
configuration validation.

The following example shows a complete configuration. Replace the device paths,
host names, and credentials with the values for your deployment:

```json
{
  "robot": {
    "type": "litearm_grip_camera",
    "id": "armA",
    "port": "/dev/serial/by-id/usb-LiteArm_FOLLOWER-if00",
    "enable_on_startup": false,
    "enable_on_connect": false,
    "zero_gravity_on_collection": false,
    "gripper_present": true,
    "gripper_channel": "can0",
    "gripper_can_id": 8,
    "gripper_calibration_path": "/var/lib/litearm/calibration/litegrip.json",
    "cameras": {
      "wrist": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-WRIST_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      },
      "front": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-FRONT_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      }
    }
  },
  "collection_robot": {
    "type": "litearm_teleop_mirror",
    "id": "armA-teleop-record",
    "reference_root": "/opt/litearm/reference/lerobot_robot_litearm",
    "reference_commit": "316355cc17ad9a7dc6084a6ce4fff18989d26866",
    "record_host": "127.0.0.1",
    "record_port": 17449,
    "arm_id": "armA",
    "session_id": "litearm-teleop-record",
    "record_protocol": "gui_bridge",
    "require_gripper": true,
    "assume_same_clock": true,
    "gripper_channel": "can0",
    "gripper_can_id": 8,
    "gripper_calibration_path": "/var/lib/litearm/calibration/litegrip.json",
    "cameras": {
      "wrist": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-WRIST_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      },
      "front": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-FRONT_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      }
    }
  },
  "collection_teleop": {
    "type": "litearm_teleop_action",
    "id": "armA-teleop-action",
    "reference_root": "/opt/litearm/reference/lerobot_robot_litearm",
    "reference_commit": "316355cc17ad9a7dc6084a6ce4fff18989d26866",
    "record_host": "127.0.0.1",
    "record_port": 17449,
    "arm_id": "armA",
    "session_id": "litearm-teleop-record",
    "record_protocol": "gui_bridge",
    "require_gripper": true,
    "assume_same_clock": true
  },
  "dataset": {
    "action_source": "current_action",
    "root": "/var/lib/litearm/datasets",
    "fps": 30,
    "video": true,
    "vcodec": "h264",
    "push_to_hub": false
  },
  "video_streams": {
    "left_wrist_camera": "https://robot-host:8443",
    "head_camera": "https://robot-host:8444"
  },
  "inference": {
    "allow_remote_motion": false,
    "model_protocol": "auto"
  },
  "mqtt": {
    "broker_host": "mqtt.example.com",
    "broker_port": 1883,
    "robot_id": "armA",
    "username": "device-username",
    "password": "******"
  }
}
```

The configuration must satisfy all of the following:

- `collection_robot` and `collection_teleop` are set together.
- Both sections carry identical record-source fields. The reference layer
  rejects a mismatch instead of pairing one stream's observation with another
  stream's action.
- `dataset.action_source` is `current_action`. A dataset created with
  `previous_state` must use a different `taskDir`.
- `robot.enable_on_startup` is `false`; the upstream teleoperation owns the
  follower at runtime.
- Both cameras use explicit, distinct selectors. `auto` cannot choose between
  two cameras.
- For the 8-D contract, `require_gripper` is `true` and exactly one gripper
  calibration source is configured.

### Record source fields

| Field | Default | Meaning |
| --- | --- | --- |
| `reference_root` | required | Pinned `lerobot_robot_litearm` checkout. |
| `reference_commit` | `316355c...` | Full commit checked before import. |
| `record_host`, `record_port` | `127.0.0.1`, `17449` | Bridge listener. |
| `arm_id` | `armA` | Bridge topic segment; must match both upstream ends. |
| `session_id` | `litearm-teleop-record` | Shared source registry key. |
| `topic_prefix` | `litearm/record_bridge/v1` | Fixed by the JSON protocol. |
| `record_protocol` | `gui_bridge` | Fixed by the pinned teleoperation revision. |
| `require_gripper` | `true` | 8-D contract. |
| `max_*_age_ms` | `100` | Local receipt-age limits. |
| `stale_s` | `0.3` | Whole-frame age limit. |
| `first_frame_timeout_s` | `10` | `teleop.connect` readiness timeout. |

The mirror also needs the gripper channel, CAN ID, and calibration. It loads
the calibration through `litegrip` without opening the CAN bus. For
production, use a measured `gripper_calibration_path`. `gripper_mount=normal`
is a nominal development shortcut; the upstream GUI and the client must use the
same physical calibration, or the millimetre column is scaled incorrectly.

## 4. Start the upstream teleoperation and bridge

1. Power both arms, bring up both CAN buses, and verify the two camera selectors
   and the follower CDC path by serial number.
2. On the leader host, start the master at the pinned revision:

   ```bash
   python -m liteteleop --role master
   ```

3. On the follower host, start the follower GUI and the recording bridge from
   the pinned `lerobot_robot_litearm` checkout:

   ```bash
   LEADER_HOST=leader-host.example
   TELEOP_PY=/path/to/teleop-venv/bin/python
   env -u PYTHONPATH -u LD_LIBRARY_PATH "$TELEOP_PY" \
     tools/teleop_record_bridge.py \
     --cdc /dev/serial/by-id/usb-LiteArm_FOLLOWER-if00 \
     --peer "$LEADER_HOST" --jport 17447 --arm-id armA --record-port 17449
   ```

   Use the same `arm_id` and Zenoh port on both hosts. The bridge tool refuses
   any teleoperation revision other than `975e337`.

4. In the upstream GUI, connect, set the payload, enable, start teleoperation,
   and confirm stable following. The bridge starts publishing `record_info` and
   the paired status frames.

The client does not start, enable, or stop the upstream GUI. That lifecycle
stays with the operator so the upstream safety workflow remains intact.

## 5. Verify and start the client

Run the doctor before starting the service:

```bash
sudo litearm doctor
```

In this mode the doctor additionally checks:

- the reference checkout exists and its commit matches `reference_commit`;
- `127.0.0.1:17449` is listening;
- both camera selectors resolve;
- the gripper calibration file is readable.

Then start the service:

```bash
sudo systemctl start litearm-robot-client
litearm logs -f
```

Expected result: the log shows the MQTT connection and the robot ID. The client
does not open the follower CDC port in this mode; it only subscribes to the
bridge.

## 6. Run a platform session

The platform advances the collector through these states:

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

| Command | Behavior in this mode |
| --- | --- |
| `teleop.connect` | Initializes the v2.1 dataset, connects the cameras and the shared record source, waits for a valid bridge pair, and enters `unconfirmed`. A missing or stale bridge returns 400; no CDC or CAN device is opened. |
| `teleop.confirm_connection` | Revalidates the latest frame and enters `ready`. |
| `teleop.start_recording` | Revalidates, creates the episode buffer, and enters `recording`. |
| Control loop | Reads the follower state and the leader target from the same bridge frame, converts the gripper to millimetres, and writes a frame at `dataset.fps`. |
| `teleop.stop_recording` | Saves the episode and returns to `ready`. |
| `teleop.disconnect` | Saves an active episode, drains video encoding, closes the cameras and source, and returns to `idle`. It does not stop the upstream teleoperation. |
| `teleop.upload` | Returns 409 while a collection session exists. Upload after disconnect. |
| `status.teleop` | Returns the recorder state; `res.error` carries the last abort reason. |
| `status.video_streams` | Reports one pane per collection camera. |

Notes:

- Use a new `taskDir` for each dataset. Do not mix `current_action` records with
  older `previous_state` drag-mode datasets.
- The platform `itemId` is for tracking only. It is never the LeRobot
  zero-based `episode_index`.
- If the bridge disappears, turns stale, reports a fault or watchdog, or the
  gripper becomes unusable, the recorder aborts the session. It discards the
  in-progress episode, sets `idle`, and keeps the session for
  `teleop.disconnect` cleanup. No partial training sample is saved.
- A successful command response is not proof that the hardware is released.
  Inspect `litearm logs` when a session fails.

## 7. Dataset contract

| Dataset field | Source | Unit |
| --- | --- | --- |
| `observation.state` | Follower measured `q_meas` | rad |
| `action` (joints) | Leader published `q_leader` | rad |
| `action` (gripper) | Follower continuous `grip_target_rad` | mm after calibration |
| `observation.images.wrist` | Local `wrist` camera | 640×480×3 |
| `observation.images.front` | Local `front` camera | 640×480×3 |
| `gripper.pos` observation | Follower measured `grip_meas_rad` | mm after calibration |
| `dataset.action_source` | `current_action` | `meta/info.json` |
| `robot_type` | `litearm_grip_camera` | `meta/info.json` |
| `codebase_version` | `v2.1` | `meta/info.json` |
| Video codec | `h264` | `meta/info.json` and the MP4 streams |
| `meta/stats.json` | Written at create and after every saved episode | Dataset metadata |

The arm action is `leader.q_published`: the leader's request before the
follower applies its limits. It is not the follower's accepted target. The
gripper action is the follower's continuous target. This mixed provenance is
the bridge's documented contract.

The platform upload path rejects a dataset that is not v2.1, lacks float32
`observation.state`/`action`, lacks a video feature, uses a non-h264 codec,
misses the metadata JSONL files, or has an empty `robot_type`. The check runs
before the archive is created.

A 7-D recording is possible with `require_gripper=false`, but the acceptance
profile for this mode is 8-D with `wrist` and `front`.

## 8. Video streams

The client starts one HTTPS WebRTC server per collection camera. The default
platform pane mapping is:

| Local camera | Platform pane | Port |
| --- | --- | --- |
| `wrist` | `left_wrist_camera` | 8443 |
| `front` | `head_camera` | 8444 |

- The platform posts an SDP offer to `<url>/offer` on each address.
- A legacy single `left_wrist_camera` entry seeds the host and port; the client
  assigns the next port to the remaining camera.
- If the platform uses a different pane name, override it with
  `video_stream.camera_slots`, for example `{"front": "right_wrist_camera"}`.
- Allow inbound TCP 8443 and 8444 and the WebRTC UDP range from the operator
  network.
- Frames are available only after the platform session connects; the cameras
  are owned by the collector, so the video servers do not open them early.

## 9. Stop, disconnect, and upload

`teleop.stop_recording` writes the episode Parquet, statistics, and metadata
synchronously, then queues the camera video encoding on a bounded background
worker and returns. The next episode can start immediately.

- Logs show `Saved episode ...` first and `Encoded N video(s) for episode ...`
  later.
- The worker uses ffmpeg first and falls back to the PyAV encoder. Check for
  `ffmpeg encoding failed ... using the PyAV encoder`; common causes are a
  missing or unwritable video directory, a missing ffmpeg, or a full disk.
- `teleop.disconnect` drains the queue before closing the dataset. A final
  disconnect or upload can therefore wait for outstanding encodes.
- If the queue is full (four pending episodes), that episode is encoded
  synchronously and the stop response waits again.

**Do not** upload or disconnect immediately after a stopped episode when the
platform has a short timeout. Wait for the `Encoded` log first. If the platform
already timed out, the episode may still exist locally; send
`teleop.disconnect`, inspect `meta/info.json` and the videos, then reconnect or
upload.

Upload the whole `dataset.root/taskDir` directory after the session returns to
`idle`. The uploader validates the v2.1 contract before compression and
packages the whole directory; `itemIds` do not trim the archive.

## 10. Failure handling

### Latched bridge errors

The reference bridge preserves the first interruption after it has published a
usable pair. The client sees `valid=false` with a reason and `teleop.connect`
waits `first_frame_timeout_s` (10 s by default) before returning 400.

| Bridge reason | Operator action |
| --- | --- |
| `teleop_stopped` | Stop the follower GUI, restart the bridge and the upstream teleoperation, start teleoperation, and confirm stable following. Do not only click "start teleoperation" again on the latched bridge. |
| `follower_disconnect_requested` | Reconnect and enable the follower, then restart the bridge. |
| `emergency_stop_requested` | Resolve the emergency stop, reset the arm through the upstream workflow, then restart the bridge. |
| `arm_settings_changed` | Exit the upstream workflow and restart the bridge with the new role, address, port, or `arm_id`. |

After the bridge publishes a new valid `record_info` and `record_status` pair,
the platform can retry `teleop.connect`.

### Inference coexistence

The direct `robot` section remains the device used by remote inference. The
client refuses `inference.prepare` with 400 while the bridge port is listening,
so the direct arm cannot contend with the upstream teleoperation for the CDC
port or CAN bus. Stop the upstream teleoperation first. The operation
coordinator then prevents a concurrent collection session.

## 11. Safety and limits

- The physical emergency stop remains mandatory. The MQTT stop path and the
  client's `stop_motion` hook are software behavior, not an emergency stop.
- Keep the operator present during powered tests and confirm payload, pose, and
  workspace before each session.
- The client does not manage the upstream GUI lifecycle, and it does not prove
  that the arms are released when a command returns.
- The arm action is the leader-published request, not the follower's accepted
  target. Do not treat the dataset action as measured follower motion.
- Hardware-free tests do not prove camera, CAN, USB, timing, or safe motion.
  Complete the acceptance run on the target robot.

## 12. Related documents

- [Configuration reference](configuration.md): every customer-facing field.
- [Deployment guide](deployment.md): install the client and start the service.
- [Operations](operations.md): logs, diagnostics, updates, and backups.
- [Troubleshooting](troubleshooting.md): symptom, cause, and action.
- [Safety](safety.md): physical safety and motion acceptance.
