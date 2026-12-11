English | [简体中文](configuration.zh-CN.md)

This reference lists the customer-facing fields in `/etc/litearm/config.local.json` and explains how secrets are stored. The setup wizard writes this file; edit it only when the wizard does not cover your case.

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

A gripperless robot with one wrist camera and remote inference:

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

`litearm setup` writes the real password when it completes. In 0.8.0 it exits with `configuration is invalid: KeyError: 'opencv'` before writing; create the file manually as described in the [deployment guide](deployment.md). Do not copy a password into a ticket, chat, or document.

The setup wizard writes the motion gates off by default. Complete the safety check, then run `sudo litearm setup --enable-motion` to enable startup hold and remote motion. In 0.8.0, set the same fields in the file manually because the wizard does not write. The example above shows the enabled state.

### Fitted LiteGrip

For a fitted LiteGrip with compliant jaws during zero-gravity collection, use this robot block:

```json
"robot": {
  "type": "litearm_grip_camera",
  "id": "80B21061",
  "port": null,
  "gripper_present": true,
  "calibration_dir": "/var/lib/litearm/calibration",
  "gripper_channel": "can1",
  "gripper_mount": "normal",
  "gripper_enable_on_connect": false,
  "enable_on_startup": false,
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
}
```

Set `gripper_channel` to the interface from `ip -br link` (for example `can1`). Match `gripper_mount` to the mounted gripper (`normal` or `reverse`), or replace it with `gripper_calibration_path` and a measured file. Keep `teleop.passive_recording=false`.

## 3. Robot fields

The defaults below are the client schema defaults. Where `litearm setup` writes a different value, the description says so.

| Field | Default | Description |
| --- | --- | --- |
| `robot.type` | `litearm_grip_camera` | Robot plugin name. Keep this value. |
| `robot.id` | none | Device ID registered on the platform. |
| `robot.port` | `null` | Serial port. `null` selects the STM32 CDC device automatically. |
| `robot.gripper_present` | `true` | `false` exposes `joint1.pos` through `joint7.pos` and disables LiteGrip operations. The setup wizard defaults to No (`false`). |
| `robot.calibration_dir` | `null` | Per-device calibration files. `litearm setup` writes `/var/lib/litearm/calibration`. |
| `robot.enable_on_startup` | `false` | Enable the arm and hold the current pose before MQTT starts. `litearm setup --enable-motion` sets it to `true`. |
| `robot.enable_on_connect` | `false` | Enable the arm when an operation connects. `litearm setup --enable-motion` sets it to `true`. |
| `robot.gripper_enable_on_connect` | `false` | Enable LiteGrip when an operation connects. Must equal `robot.enable_on_connect` when `gripper_present` is true, except in zero-gravity drag mode, where `false` keeps the gripper compliant and hand-movable. |
| `robot.startup_payload_mass_kg` | `null` | Measured end-effector payload mass in kg. Required with a fitted gripper and startup enable. |
| `robot.startup_payload_com_m` | `null` | Measured payload centre of mass in the flange frame, `[x, y, z]` in metres. |
| `robot.disable_on_disconnect` | `false` | Keep the arm enabled after an operation disconnects. |
| `robot.zero_gravity_on_collection` | `false` | Enter drag-teach mode during collection. The setup wizard writes `true`. During collection it requires `enable_on_connect=true` and `teleop.passive_recording=false`. |
| `robot.cameras.wrist.index_or_path` | `auto` | `auto` resolves by USB identity; a by-id path is also accepted. |
| `robot.cameras.wrist.width` | `640` | Capture width. |
| `robot.cameras.wrist.height` | `480` | Capture height. |
| `robot.cameras.wrist.fps` | `30` | Capture frame rate. |
| `robot.gripper_channel` | `can0` | SocketCAN interface for LiteGrip. Read the actual name from `ip -br link`; some hosts enumerate it as `can1` or higher. The interface must be up. Ignored when `gripper_present` is false. |
| `robot.gripper_can_id` | `8` | LiteGrip CAN ID. |
| `robot.gripper_calibration_path` | `null` | Absolute path to a measured LiteGrip calibration JSON. Set exactly one of this field and `robot.gripper_mount` when `gripper_present` is true. |
| `robot.gripper_mount` | `null` | Calibration template for a fitted LiteGrip: `normal` or `reverse`. Set exactly one of this field and `robot.gripper_calibration_path`. The template is nominal; use a measured file when one is available. |

When `gripper_present=true`, set exactly one calibration source. Put a measured LiteGrip calibration JSON under `/var/lib/litearm/calibration/` and set `robot.gripper_calibration_path` to its absolute path. If you do not have a measured file, set `robot.gripper_mount` to the template that matches the mounted gripper. The packaged configuration template uses `gripper_mount: normal`; replace it with `gripper_calibration_path` when you have a measured file. The client does not bring up the SocketCAN interface: run `ip -br link`, set `robot.gripper_channel` to the name shown, and bring the interface up before starting the service.

In zero-gravity drag mode (`robot.zero_gravity_on_collection=true`), you may set `robot.gripper_enable_on_connect=false` with `robot.enable_on_connect=true` and `teleop.passive_recording=false`. The client enables the gripper with zero torque so you can open and close the jaws by hand. Do not disable the motor to free the jaws.

With `zero_gravity_on_collection=true`, a successful connect logs `zero-gravity drag-teach active`. If the arm holds its pose instead, check that `enable_on_connect` is `true` and that the service was restarted. If the jaws still resist your hand, `gripper_enable_on_connect` is still `true`.

A fitted gripper requires measured payload mass and centre of mass. The setup wizard asks for them when motion is enabled; only the operator can measure them. The client applies the configured values at startup while the arm is disabled and verifies the readback before enabling. `sudo litearm arm payload <kg> <x> <y> <z>` applies the same values during maintenance.

Keep `robot.calibration_dir`, `robot.gripper_calibration_path`, `dataset.root`, and `inference.inference_log_path` absolute. `litearm setup` writes paths under `/var/lib/litearm`; a relative path in a hand-edited file resolves against the service directory and can be replaced during an upgrade.

`litearm doctor` decodes the whole file with the same schema as the service startup. An unknown field, a wrong value type, or an invalid combination such as mismatched arm and gripper enable flags outside zero-gravity mode is reported as a `configuration decode` failure.

In 0.8.0, a valid OpenCV camera configuration is also reported as `configuration decode: KeyError: 'opencv'`. Check `litearm logs` for the service startup result before changing the file; see [troubleshooting](troubleshooting.md).

## 4. Dataset fields

| Field | Default | Description |
| --- | --- | --- |
| `dataset.root` | `/var/lib/litearm/datasets` | Dataset root. Keep it on a disk with free space for recordings. |
| `dataset.fps` | `30` | Recording frame rate. |
| `dataset.video` | `true` | Encode video. |
| `dataset.action_source` | `current_action` | `current_action` labels each frame with the same-frame state. `previous_state` labels it with the preceding state; `next_state` labels it with the next successfully recorded state and is what `litearm setup` writes. A dataset must use one rule; start a new dataset when the rule changes. |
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
| `inference.model_protocol` | `auto` | `auto`, `http_json`, `pi05_http`, `openpi_websocket`, legacy `gr00t_http`, or `disabled`. |
| `inference.model_family` | `auto` | `auto`, `gr00t`, `pi0`, or `generic`. |
| `inference.model_url_override` | empty | Local override for the inference service URL. Leave empty to use the URL from the operation. |
| `inference.gr00t_predict_path` | `/act_multi_steps` | Action-chunk endpoint. |
| `inference.action_chunk_execute_steps` | `8` | Request the next 16-step chunk after 8 executed actions so the remaining buffer covers model latency at 30 Hz. |
| `inference.request_timeout_s` | `10.0` | Per-request timeout. |
| `inference.max_action_age_s` | `0.5` | Maximum age of an action chunk. |
| `inference.max_arm_delta_rad` | `0.15` | Maximum per-step arm change. |
| `inference.auth_token_env` | `LITEARM_MODEL_API_KEY` | Environment variable that holds the model token. |

Remote inference is optional. A deployment that only collects data leaves `model_protocol` at `disabled` or does not configure an inference URL.

## 7. Teleoperation and video fields

| Field | Description |
| --- | --- |
| `teleop.type` | `litearm_echo` for the echo teleoperator. |
| `teleop.passive_recording` | `true` records measured joint poses without sending motor targets. Set `false` when `robot.enable_on_connect=true`; `litearm_echo` rejects the combination. |
| `video_streams.left_wrist_camera` | Public URL that the platform reports to the browser. Use `https://<robot-host>:8443`. |

### Video streams

The client starts one HTTPS WebRTC server per camera only when `video_streams` is not empty. The platform reports the configured panes to the operator browser, and the browser connects to the robot directly on TCP 8443. The client does not require video streaming to start or enter zero-gravity drag mode.

```json
"video_streams": {
  "left_wrist_camera": "https://192.168.1.20:8443"
},
"video_stream": {
  "port": 8443,
  "bind_host": "0.0.0.0",
  "fps": 30,
  "cert_dir": ".tmp/video-certs"
}
```

| Field | Default | Description |
| --- | --- | --- |
| `video_stream.port` | `8443` | HTTPS port used when the URL does not specify one. |
| `video_stream.bind_host` | `0.0.0.0` | Local bind address. |
| `video_stream.fps` | `30` | Stream frame rate. |
| `video_stream.cert_dir` | `.tmp/video-certs` | Certificate directory, resolved from the service working directory. |
| `video_stream.camera_slots` | `{}` | Override the platform pane name for a camera. Defaults: `wrist` to `left_wrist_camera`, `front` to `head_camera`. |

- The URL host must be reachable from the operator browser. `127.0.0.1` works only when the browser runs on the robot host.
- With two cameras, the front camera uses `head_camera` and the next port (`8444`) on the same host unless you provide an explicit URL or set `camera_slots`.
- The client generates a self-signed certificate under `cert_dir`. It covers the URL host, `localhost`, and the host's local IP addresses. Open `https://<robot-host>:8443/` once in the browser and accept the certificate before the platform video pane connects.
- Allow inbound TCP 8443 from the operator network. Empty `video_streams` reports no streams to the platform and leaves the video panes empty.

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

The doctor validates JSON syntax, field types, device resolution, and connectivity. A configuration that the client cannot load stops the service at startup; check `litearm logs`.
