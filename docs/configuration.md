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
    "action_source": "previous_state"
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
    "passive_recording": true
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
| `robot.gripper_present` | `true` | `false` exposes `joint1.pos` through `joint7.pos` and disables LiteGrip operations. |
| `robot.calibration_dir` | `/var/lib/litearm/calibration` | Per-device calibration files. |
| `robot.enable_on_startup` | `true` | Enable the arm and hold the current pose before MQTT starts. |
| `robot.enable_on_connect` | `true` | Enable the arm when an operation connects. |
| `robot.disable_on_disconnect` | `false` | Keep the arm enabled after an operation disconnects. |
| `robot.zero_gravity_on_collection` | `true` | Enter drag-teach mode during collection. |
| `robot.cameras.wrist.index_or_path` | `auto` | `auto` resolves by USB identity; a by-id path is also accepted. |
| `robot.cameras.wrist.width` | `640` | Capture width. |
| `robot.cameras.wrist.height` | `480` | Capture height. |
| `robot.cameras.wrist.fps` | `30` | Capture frame rate. |
| `robot.gripper_channel` | `can0` | SocketCAN interface for LiteGrip. Ignored when `gripper_present` is false. |
| `robot.gripper_can_id` | `8` | LiteGrip CAN ID. |

A fitted gripper requires measured payload mass and centre of mass. The setup wizard does not measure them. Apply the values with `sudo litearm arm payload <kg> <x> <y> <z>` while the service is stopped and the values are known.

## 4. Dataset fields

| Field | Default | Description |
| --- | --- | --- |
| `dataset.root` | `/var/lib/litearm/datasets` | Dataset root. Keep it on a disk with free space for recordings. |
| `dataset.fps` | `30` | Recording frame rate. |
| `dataset.video` | `true` | Encode video. |
| `dataset.action_source` | `previous_state` | Label each frame with the preceding successful state from the same episode. |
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
| `inference.model_protocol` | `auto` | `auto`, `gr00t_http`, `http_json`, `openpi_websocket`, or `disabled`. |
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
| `teleop.type` | `litearm_echo` for the passive echo teleoperator. |
| `teleop.passive_recording` | `true` records measured joint poses without sending motor targets. |
| `video_streams.left_wrist_camera` | Public URL that the platform reports to the browser. Use `https://<robot-host>:8443`. |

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
