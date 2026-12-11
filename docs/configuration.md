English | [简体中文](configuration.zh-CN.md)

This reference lists the customer-facing fields in `/etc/litearm/config.local.json` and explains how secrets are stored. The setup wizard writes the basic single-camera configuration; edit the file when you use the default isomorphic teleoperation collection mode or another case the wizard does not cover.

# Configuration reference

## 1. File locations

| File | Purpose | Mode |
| --- | --- | --- |
| `/etc/litearm/config.local.json` | Client configuration. | 0600, owner `litearm` |
| `/etc/litearm/client.env` | Optional environment secrets for the service. | 0600, owner `litearm` |

The service reads `client.env` when the file exists. Put the model token there, not in the JSON file.

After a configuration change, restart the service:

```bash
sudo systemctl restart litearm-robot-client
```

## 2. Minimal configuration

A gripperless robot with one wrist camera, the single-arm zero-gravity drag
mode, and remote inference. For the default isomorphic teleoperation collection
mode, see the [full collection example](#full-collection-example) below.

```json
{
  "robot": {
    "type": "litearm_grip_camera",
    "id": "80B21061",
    "port": null,
    "gripper_present": false,
    "calibration_dir": "/var/lib/litearm/calibration",
    "enable_on_startup": true,
    "enable_on_connect": true,
    "zero_gravity_on_collection": true,
    "cameras": {
      "wrist": {
        "type": "opencv",
        "index_or_path": "auto",
        "width": 640,
        "height": 480,
        "fps": 30
      }
    }
  },
  "dataset": {
    "root": "/var/lib/litearm/datasets",
    "fps": 30,
    "video": true,
    "action_source": "next_state"
  },
  "mqtt": {
    "broker_host": "mqtt.example.com",
    "broker_port": 1883,
    "robot_id": "80B21061",
    "username": "device-username",
    "password": "******"
  },
  "inference": {
    "allow_remote_motion": true,
    "task_instruction": "pick and place",
    "model_protocol": "auto",
    "model_family": "auto",
    "model_url_override": "",
    "gr00t_predict_path": "/act_multi_steps",
    "action_chunk_execute_steps": 8,
    "auth_token_env": "LITEARM_MODEL_API_KEY"
  },
  "teleop": {
    "type": "litearm_echo",
    "passive_recording": false
  },
  "video_streams": {
    "left_wrist_camera": "https://robot-host:8443"
  }
}
```

`litearm setup` writes the real password. Do not copy a password into a ticket, chat, or document.

The setup wizard writes the motion gates off by default. Complete the safety check, then run `sudo litearm setup --enable-motion` to enable startup hold and remote motion. The example above shows the enabled state.

## 3. Robot fields

| Field | Default | Description |
| --- | --- | --- |
| `robot.type` | `litearm_grip_camera` | Robot plugin name. Keep this value. |
| `robot.id` | none | Device ID registered on the platform. |
| `robot.port` | `null` | Serial port. `null` selects the STM32 CDC device automatically. |
| `robot.gripper_present` | `true` | `false` exposes `joint1.pos` through `joint7.pos` and disables LiteGrip operations. The setup wizard defaults to No (`false`). |
| `robot.calibration_dir` | `null` | Per-device calibration files. `litearm setup` writes `/var/lib/litearm/calibration`. |
| `robot.enable_on_startup` | `false` | Enable the arm and hold the current pose before MQTT starts. `litearm setup --enable-motion` sets it to `true`. Must be `false` when `collection_robot` is configured; the upstream teleoperation owns the arm at runtime. |
| `robot.enable_on_connect` | `false` | Enable the arm when an operation connects. `litearm setup --enable-motion` sets it to `true`. |
| `robot.gripper_enable_on_connect` | `false` | Enable LiteGrip when an operation connects. Must equal `robot.enable_on_connect` when `gripper_present` is true, except in zero-gravity drag mode (`zero_gravity_on_collection=true`), where `false` keeps the gripper compliant and hand-movable. |
| `robot.startup_payload_mass_kg` | `null` | Measured end-effector payload mass in kg. Required with a fitted gripper and startup enable. |
| `robot.startup_payload_com_m` | `null` | Measured payload centre of mass in the flange frame, `[x, y, z]` in metres. |
| `robot.disable_on_disconnect` | `false` | Keep the arm enabled after an operation disconnects. |
| `robot.zero_gravity_on_collection` | `false` | Enter drag-teach mode during collection. The setup wizard writes `true`; leave it `false` in the teleoperation record mode. |
| `robot.cameras` | required | One camera named `wrist`, or exactly `wrist` and `front`. A dual-camera robot requires an explicit selector for each camera; `auto` and `camera_match` are single-camera only. |
| `robot.cameras.wrist.index_or_path` | `auto` | `auto` probes the V4L2 nodes when an operation connects and selects a color camera that delivers 640×480; a by-id path or index is also accepted. `auto` is single-camera only. |
| `robot.cameras.wrist.width` | `640` | Capture width. |
| `robot.cameras.wrist.height` | `480` | Capture height. |
| `robot.cameras.wrist.fps` | `30` | Capture frame rate. |
| `robot.cameras.front.index_or_path` | none | Second camera for a dual-camera robot. Required with `front`; use an explicit, distinct selector. |
| `robot.cameras.front.width` | `640` | Capture width. |
| `robot.cameras.front.height` | `480` | Capture height. |
| `robot.cameras.front.fps` | `30` | Capture frame rate. |
| `robot.camera_fourcc` | `null` | Optional forced V4L2 pixel format for `opencv` cameras, for example `YUYV`. When `null`, an `auto` camera tries YUYV, MJPG, then the driver default. |
| `robot.gripper_channel` | `can0` | SocketCAN interface for LiteGrip. Ignored when `gripper_present` is false. |
| `robot.gripper_can_id` | `8` | LiteGrip CAN ID. |
| `robot.gripper_calibration_path` | `null` | Measured LiteGrip calibration file. Configure exactly one of this field and `robot.gripper_mount` when a gripper is present. |
| `robot.gripper_mount` | `null` | `normal` or `reverse` nominal template. A development shortcut; use a measured calibration in production. |

The `auto` selector probes the first capture node of each V4L2 interface when
an operation connects. It skips metadata, depth, and IR nodes, tries YUYV, MJPG,
then the driver default unless `robot.camera_fourcc` is set, and logs the
selected device, format, and frame size. The probe runs in a killable
subprocess, so one unresponsive node does not block the client.

In zero-gravity drag mode (`robot.zero_gravity_on_collection=true`), you may set `robot.gripper_enable_on_connect=false` with `robot.enable_on_connect=true` and `teleop.passive_recording=false`. The client enables the gripper with zero torque so you can open and close the jaws by hand. Do not disable the motor to free the jaws.

In the teleoperation record mode, both cameras must use 640×480 at 30 fps.
A fitted gripper requires measured payload mass and centre of mass. The setup
wizard asks for them when motion is enabled; only the operator can measure
them. The client applies the configured startup values while the arm is
disabled and verifies the readback before enabling. `sudo litearm arm payload
<kg> <x> <y> <z>` applies the same values during maintenance.

Keep `robot.calibration_dir`, `dataset.root`, and `inference.inference_log_path`
absolute. `litearm setup` writes paths under `/var/lib/litearm`; a relative path
in a hand-edited file resolves against the service directory and can be
replaced during an upgrade.

`litearm doctor` decodes the whole file with the same schema as the service
startup. An unknown field, a wrong value type, or an invalid combination such
as mismatched arm and gripper enable flags outside zero-gravity mode is
reported as a `configuration decode` failure.

## 4. Dataset fields

| Field | Default | Description |
| --- | --- | --- |
| `dataset.root` | `/var/lib/litearm/datasets` | Dataset root. Keep it on a disk with free space for recordings. |
| `dataset.fps` | `30` | Recording frame rate. |
| `dataset.video` | `true` | Encode video. |
| `dataset.vcodec` | `h264` | Video codec. The platform upload path rejects a dataset whose video feature is not `h264`. |
| `dataset.action_source` | `current_action` | `current_action` labels each frame with the same-frame state. `previous_state` labels it with the preceding state; `next_state` labels it with the next successfully recorded state and is what `litearm setup` writes for the single-arm drag mode. A dataset must use one rule; start a new dataset when the rule changes. |
| `dataset.push_to_hub` | `false` | Upload to the Hugging Face Hub. Leave false for platform uploads. |

## 5. MQTT fields

| Field | Description |
| --- | --- |
| `mqtt.broker_host` | Broker host from the device registration page. |
| `mqtt.broker_port` | Broker port. The current release uses 1883. |
| `mqtt.robot_id` | Must equal `robot.id`. |
| `mqtt.client_id` | Optional. Defaults to `GID_robot@@@<robot_id>`. |
| `mqtt.username` | Device credential from the platform. |
| `mqtt.password` | Device secret from the platform. |

## 6. Inference fields

| Field | Default | Description |
| --- | --- | --- |
| `inference.allow_remote_motion` | `false` | Local motion permission. Remote actions are dispatched only when this is true and a session is started. |
| `inference.task_instruction` | empty | Task text sent to the policy. Set the text used during training. |
| `inference.model_protocol` | `auto` | `auto`, `http_json`, `pi05_http`, `openpi_websocket`, legacy `gr00t_http`, or `disabled`. `auto` selects `gr00t_http` for a model name containing `gr00t`, `openpi_websocket` for a `ws://` or `wss://` URL, and `http_json` otherwise. Set `pi05_http` explicitly for the HTTP MessagePack service. |
| `inference.model_family` | `auto` | `auto`, `gr00t`, `pi0`, or `generic`. |
| `inference.model_url_override` | empty | Local override for the inference service URL. Leave empty to use the URL from the operation. |
| `inference.gr00t_predict_path` | `/act_multi_steps` | Legacy GR00T action-chunk endpoint. |
| `inference.pi05_predict_path` | `/act_multi_steps` | HTTP MessagePack action endpoint, relative to the service route prefix. |
| `inference.action_chunk_execute_steps` | `8` | Request the next 16-step chunk after 8 executed actions so the remaining buffer covers model latency at 30 Hz. |
| `inference.request_timeout_s` | `10.0` | Per-request timeout. |
| `inference.max_action_age_s` | `0.5` | Maximum age of an action chunk. |
| `inference.max_arm_delta_rad` | `0.15` | Maximum per-step arm change. |
| `inference.max_gripper_delta_mm` | `5.0` | Maximum per-step gripper change in millimetres. |
| `inference.auth_token_env` | `LITEARM_MODEL_API_KEY` | Environment variable that holds the model token. |

The HTTP MessagePack transport sends `observation.images.front`,
`observation.images.wrist`, an eight-value `observation.state` (seven joint
radians plus the gripper position in millimetres), and the task instruction.
Both images are required, so deploy the robot with the `wrist` and `front`
cameras. Its prepare performs a TCP connectivity check only; it does not
request `/health` or `/modality_config`.

Remote inference is optional. A deployment that only collects data leaves
`model_protocol` at `disabled` or does not configure an inference URL.

## 7. Collection and video fields

The client supports two collection action sources through the same MQTT state
machine:

- the default isomorphic teleoperation record mode, selected by
  `collection_robot` + `collection_teleop`;
- the single-arm zero-gravity drag mode, selected by `teleop`.

The [data collection usage guide](data-collection.md) covers the default mode.
The [single-arm drag collection guide](single-arm-collection.md) covers the
zero-gravity drag workflow and its two field failures.

| Field | Default | Description |
| --- | --- | --- |
| `collection_robot.type` | none | `litearm_teleop_mirror`. Read-only follower mirror; owns `wrist` and `front`. |
| `collection_teleop.type` | none | `litearm_teleop_action`. Read-only leader and gripper action source. |
| `collection_robot`, `collection_teleop` | none | Set both sections together or neither. Both must carry identical record-source fields. See the [full collection example](#full-collection-example) and the record source field table below. |
| `teleop.type` | none | `litearm_echo` for the single-arm echo teleoperator. Omit `teleop` or set it to `null` in the teleoperation record mode. |
| `teleop.passive_recording` | `false` | `true` records measured joint poses without sending motor targets. Set `false` when `robot.enable_on_connect=true`; `litearm_echo` rejects the combination, so zero-gravity drag requires `false`. |
| `video_streams` | empty | Map of platform pane name to public HTTPS WebRTC URL. Use one entry per camera. |
| `video_streams.left_wrist_camera` | none | URL reported for the `wrist` camera, normally `https://<robot-host>:8443`. |
| `video_streams.head_camera` | none | URL reported for the `front` camera, normally `https://<robot-host>:8444`. A legacy single `left_wrist_camera` entry seeds the host and port; the client assigns the next port to the second camera. |
| `video_stream.port` | `8443` | First local HTTPS port. Each additional camera uses the next free port. |
| `video_stream.bind_host` | `0.0.0.0` | Bind address of the local WebRTC servers. |
| `video_stream.fps` | `30` | Frame rate served to the platform. |
| `video_stream.camera_slots` | empty | Local camera name to platform pane name override, for example `{"front": "right_wrist_camera"}`. |

The collection camera is owned by the recorder, so video frames are available
only after the platform connects the session. The client never opens a camera
before collection starts. The legacy drag mode has one collection camera and
reports only `left_wrist_camera`; the `head_camera` entry applies when a
`front` camera exists.

### Full collection example

The following configuration combines the direct `robot` section, the
collection source, the dataset, video, inference, and MQTT. Replace the device
paths, host names, and credentials with the values for your deployment:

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
is a nominal development shortcut; the upstream GUI and the client must use
the same physical calibration, or the millimetre column is scaled incorrectly.

## 8. Secrets

- Store the MQTT password only in `config.local.json` at mode 0600.
- Store the model token only in `/etc/litearm/client.env`.
- Never commit either file to Git.
- Rotate a secret by editing the file and restarting the service.
- `litearm diag` redacts both files.

## 9. Validation

After editing the configuration:

```bash
sudo litearm doctor
sudo systemctl restart litearm-robot-client
```

The doctor validates JSON syntax, field types, device resolution, and
connectivity. When `collection_robot` is configured, it also checks the
reference checkout commit, the bridge port, both camera selectors, and the
gripper calibration source. A configuration that the client cannot load stops
the service at startup; check `litearm logs`.
