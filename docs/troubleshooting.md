English | [简体中文](troubleshooting.zh-CN.md)

This guide maps common field symptoms to causes and actions. Run `sudo litearm doctor` and `litearm logs` first; most entries can be confirmed from their output.

# Troubleshooting

## 1. Installation

| Symptom | Cause | Action |
| --- | --- | --- |
| `install.sh` exits with an unsupported system message | Not Ubuntu or not x86_64 | Use Ubuntu 22.04, 24.04, or 26.04 x86_64. |
| `Permission denied` during install | The installer was not run with root | Run `sudo ./install.sh`. |
| `No space left on device` | The package and virtual environment need about 3 GB | Free space under `/opt` and `/var`, then rerun. |
| `litearm: command not found` | The installer did not finish | Check the install output, then rerun `sudo ./install.sh`. |

## 2. Serial port and arm

| Symptom | Cause | Action |
| --- | --- | --- |
| `/dev/ttyACM0` does not exist | USB cable, power, or driver | Check the cable and arm power, then replug. Use a data-capable cable. |
| `Permission denied` on the serial port | The service user is not in `dialout` | Run `sudo usermod -aG dialout litearm`, then restart the service. |
| Arm does not enable | Emergency stop or fault latch | Release the physical emergency stop. If the firmware reports a latched fault, stop the service and run `sudo litearm arm reset`; do not clear a latch without checking the cause. |
| Arm holds but does not move | Collection is active, or remote motion is disabled | Collection and inference are mutually exclusive. Check `inference.allow_remote_motion` and the operation state. |
| Arm drops after a USB disconnect | The firmware watchdog tripped | Reconnect the USB device, read the arm state, and enable again after the fault is cleared. |
| Gripper does not connect; doctor reports `CAN ... down or missing` | `robot.gripper_channel` is not the actual SocketCAN interface, or the interface is down | Run `ip -br link`, set `robot.gripper_channel` to the name shown, and bring the interface up: `sudo ip link set <name> up type can bitrate 1000000`. |

## 3. Camera and video

| Symptom | Cause | Action |
| --- | --- | --- |
| `wrist` camera cannot be resolved | No `/dev/video*`, or the camera is busy | Run `ls -l /dev/video*`. Close other camera applications. Replug the camera. |
| Camera index changes after reboot | The index is not stable | Use `index_or_path: "auto"` or a `/dev/v4l/by-id/...` path. |
| Video pane is black | Firewall, certificate, or network | Allow inbound TCP 8443, trust the robot certificate in the browser, and confirm the browser can reach the robot host. |
| Video stream is missing from the platform | `video_streams` is empty or the camera name differs | Confirm `video_streams.left_wrist_camera` and restart the service. |

## 4. MQTT and platform

| Symptom | Cause | Action |
| --- | --- | --- |
| `Connected with result code 5` | Broker rejected the credentials | Copy the username and password again from the device registration page. |
| The client reconnects every few seconds | Another client uses the same client ID | Stop the other client. Each robot ID must have one active connection. |
| Platform shows the device offline | Service stopped, MQTT disconnected, or wrong robot ID | Run `litearm status` and `litearm logs`. Confirm `mqtt.robot_id` equals `robot.id`. |
| Platform commands time out | Outbound firewall or broker DNS | Confirm outbound access to the broker host and port. |

## 5. Inference

| Symptom | Cause | Action |
| --- | --- | --- |
| Prepare fails with a health check error | Inference URL or network | Open `<url>/health` from the robot host. Use the route prefix, not a dashboard URL. |
| Prepare fails with a task instruction error | Empty task text | Set `inference.task_instruction` to the training text. |
| Actions are rejected as stale | Inference latency exceeds `max_action_age_s` | Lower `control_hz`, increase `action_chunk_execute_steps`, or review the configured age limit with LiteArm support. |
| Actions are rejected for delta limits | The model output differs too much from the current pose | Keep the arm near the training initial pose, or review `max_arm_delta_rad` with LiteArm support. Do not raise limits without a safety review. |
| Model returns HTTP 401 or 403 | Missing or expired model token | Put the current token in `/etc/litearm/client.env` under the variable named by `inference.auth_token_env`, then restart. |

## 6. Service and logs

| Symptom | Cause | Action |
| --- | --- | --- |
| Service exits immediately after start | Invalid configuration or a missing device | `litearm logs` shows the startup error. Run `litearm doctor`. |
| Doctor reports `configuration decode` FAIL | Unknown field or an invalid combination in the configuration | Compare the file with the installed [configuration reference](configuration.md). Pass the startup payload values for a fitted gripper, and keep the arm and gripper enable flags equal. |
| Doctor reports only `configuration decode: KeyError: 'opencv'` | In 0.8.0, `litearm doctor` decodes before the OpenCV camera type is registered; the service startup path does not have this gap | If `litearm logs` shows the service loaded the configuration and connected to MQTT, continue. Treat any other decode error as a real configuration defect. |
| `litearm setup` exits with `configuration is invalid: KeyError: 'opencv'` and writes no file | 0.8.0 setup decodes the OpenCV camera configuration through the same path that does not register the camera type | Create `/etc/litearm/config.local.json` from the [configuration reference](configuration.md), set mode 0600 and owner `litearm`, then continue. The service startup path decodes the same file. |
| Configuration decode reports `configure exactly one gripper calibration source` | A fitted LiteGrip has neither `robot.gripper_mount` nor `robot.gripper_calibration_path` | Set exactly one field: `gripper_mount` (`normal` or `reverse`) without a measured file, or `gripper_calibration_path` with a measured JSON. |
| Service cannot access the serial port | Another process owns `/dev/ttyACM0` | Stop the other client. Only one process may own the serial port. |
| Disk fills during recording | Dataset root on a small partition | Point `dataset.root` to a larger disk, or archive datasets. |

## 7. Diagnostic bundle

When the tables do not resolve the issue:

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

Send the bundle with the client version and the approximate time of the failure. The bundle redacts passwords, tokens, and cloud credentials.
