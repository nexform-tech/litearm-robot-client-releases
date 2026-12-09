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

## 3. Camera and video

| Symptom | Cause | Action |
| --- | --- | --- |
| `wrist` camera cannot be resolved | No `/dev/video*`, or the camera is busy | Run `ls -l /dev/video*`. Close other camera applications. Replug the camera. |
| `front` camera cannot be resolved | The dual-camera selector is `auto` or not set | Set an explicit, distinct `index_or_path` for each camera. `auto` is single-camera only. |
| Camera index changes after reboot | The index is not stable | Use `index_or_path: "auto"` or a `/dev/v4l/by-id/...` path. For two cameras, use one by-id path per camera. |
| Video pane is black | Firewall, certificate, or network | Allow inbound TCP 8443 and 8444, trust the robot certificate in the browser, and confirm the browser can reach the robot host. |
| Video stream is missing from the platform | `video_streams` is empty or the camera name differs | Confirm the pane entries and restart the service. In the teleoperation record mode, the default panes are `left_wrist_camera` (8443) and `head_camera` (8444). |
| Second video pane never appears | The first URL is the only `video_streams` entry, or the pane name differs | Add both URLs, or let the client derive the second port from a single legacy entry. Override the pane name with `video_stream.camera_slots`. |

## 4. Data collection

| Symptom | Cause | Action |
| --- | --- | --- |
| `teleop.connect` returns 400 and the log says the record stream is not ready | The upstream teleoperation or bridge is not running, or the follower is not following | Start the upstream master, follower GUI, and bridge at the pinned revision. Confirm stable following, then retry. |
| `teleop.connect` returns 400 after about 10 s | The bridge latched an interruption such as `teleop_stopped` | Read the reason in the client log. Restart the bridge and upstream teleoperation; do not only click "start teleoperation" again. |
| The log reports an upstream SHA mismatch | The upstream teleoperation is not at commit `975e337` | Restart the upstream process at the pinned revision and restart the bridge. |
| The log reports a reference commit mismatch | `reference_root` points at the wrong checkout | Point `reference_root` at the pinned `lerobot_robot_litearm` checkout and restart the service. |
| The episode is discarded during recording | Bridge stale, follower fault, watchdog, or invalid gripper | The recorder aborts and saves no partial episode. Resolve the bridge state, send `teleop.disconnect`, then reconnect. |
| `teleop.stop_recording` times out | The video encoding queue was full or encoding fell back to PyAV | Check `ffmpeg`, the video directory permissions, and free disk space. Wait for the `Encoded` log before disconnect or upload. |
| `teleop.upload` returns 409 | A collection session is still active | Send `teleop.disconnect`, wait for `idle`, then upload. |
| `inference.prepare` returns 400 | The teleoperation bridge is still listening on 17449 | Stop the upstream teleoperation first. Collection and inference cannot run together. |

## 5. MQTT and platform

| Symptom | Cause | Action |
| --- | --- | --- |
| `Connected with result code 5` | Broker rejected the credentials | Copy the username and password again from the device registration page. |
| The client reconnects every few seconds | Another client uses the same client ID | Stop the other client. Each robot ID must have one active connection. |
| Platform shows the device offline | Service stopped, MQTT disconnected, or wrong robot ID | Run `litearm status` and `litearm logs`. Confirm `mqtt.robot_id` equals `robot.id`. |
| Platform commands time out | Outbound firewall or broker DNS | Confirm outbound access to the broker host and port. |

## 6. Inference

| Symptom | Cause | Action |
| --- | --- | --- |
| Prepare fails with a health check error | Inference URL or network | For `gr00t_http`, open `<url>/health` from the robot host. For the HTTP MessagePack transport, prepare checks TCP only; confirm the host and port and use the route prefix, not a dashboard URL. |
| Prepare fails with a task instruction error | Empty task text | Set `inference.task_instruction` to the training text. |
| Actions are rejected as stale | Inference latency exceeds `max_action_age_s` | Lower `control_hz`, increase `action_chunk_execute_steps`, or review the configured age limit with LiteArm support. |
| Actions are rejected for delta limits | The model output differs too much from the current pose | Keep the arm near the training initial pose, or review `max_arm_delta_rad` with LiteArm support. Do not raise limits without a safety review. |
| Model returns HTTP 401 or 403 | Missing or expired model token | Put the current token in `/etc/litearm/client.env` under the variable named by `inference.auth_token_env`, then restart. |

## 7. Service and logs

| Symptom | Cause | Action |
| --- | --- | --- |
| Service exits immediately after start | Invalid configuration or a missing device | `litearm logs` shows the startup error. Run `litearm doctor`. |
| Doctor reports `configuration decode` FAIL | Unknown field or an invalid combination in the configuration | Compare the file with the installed [configuration reference](configuration.md). Pass the startup payload values for a fitted gripper, and keep the arm and gripper enable flags equal. |
| Service cannot access the serial port | Another process owns `/dev/ttyACM0` | Stop the other client. Only one process may own the serial port. |
| Disk fills during recording | Dataset root on a small partition | Point `dataset.root` to a larger disk, or archive datasets. |

## 8. Diagnostic bundle

When the tables do not resolve the issue:

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

Send the bundle with the client version and the approximate time of the failure. The bundle redacts passwords, tokens, and cloud credentials.
