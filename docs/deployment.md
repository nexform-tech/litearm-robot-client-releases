English | [简体中文](deployment.zh-CN.md)

This guide takes a LiteArm robot host from a fresh Ubuntu installation to a running LiteArm Robot Client service that the platform can see. It is written for field engineers and integrators who have physical access to the robot.

# Deployment guide

## 1. Before you start

You need:

- A LiteArm arm with the firmware supported by the release. Check `litearm version` and the release notes.
- One USB camera for the wrist view. The default selector is `auto`, which probes the V4L2 nodes when an operation connects and selects a usable color camera.
- A second `front` camera and the upstream `litearm-teleop-isomorphic` process when you use the default collection mode. See the [data collection usage guide](data-collection.md).
- A LiteGrip gripper only when the robot has one. A gripperless arm uses seven joint fields.
- A physical emergency stop within reach during every powered test.
- An Ubuntu 22.04, 24.04, or 26.04 x86_64 host with `sudo`.
- The device ID and MQTT credentials issued by the LiteArm cloud platform.
- Outbound network access to the MQTT broker and the dataset object store. If remote inference is used, outbound access to the inference service URL.
- Inbound TCP 8443 and 8444 from operator browsers when the video stream is used.

**Do not** install on a host that is already running another robot client that owns the serial port. Stop the other client first.

## 2. Prepare the host

Install the system packages the client uses:

```bash
sudo apt-get update
sudo apt-get install -y ffmpeg curl libgl1
# Ubuntu 24.04 and later renamed the GLib runtime package.
if apt-cache show libglib2.0-0t64 >/dev/null 2>&1; then
  sudo apt-get install -y libglib2.0-0t64
else
  sudo apt-get install -y libglib2.0-0
fi
```

If the robot has a LiteGrip gripper, also install the SocketCAN tools:

```bash
sudo apt-get install -y can-utils
```

Connect the arm and camera. Confirm the devices exist:

```bash
ls -l /dev/ttyACM0
ls -l /dev/video*
```

The arm normally appears as `/dev/ttyACM0`. With `index_or_path: "auto"`, the client probes the first capture node of each V4L2 interface when an operation connects, skips metadata, depth, and IR nodes, and selects a color camera that delivers 640×480. The node can move between `/dev/video0` and `/dev/video2` without changing the configuration. A by-id path is also accepted when the camera must be pinned to one device.

Connect the camera directly to a USB 3 port. USB 2.0 can stream 640×480 at 30 fps, but with little headroom.

**Do not** run the client while the arm is in an emergency-stop or fault state. Release the physical emergency stop before starting the service.

## 3. Download and verify the package

Download the release artifact and the checksum file from the same release. Set `VERSION` to the version shown on the release page; the example uses `0.1.0`:

```bash
VERSION=0.1.0
BASE="https://github.com/nexform-tech/litearm-robot-client-releases/releases/download/v${VERSION}"
curl -fLO "${BASE}/litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
curl -fLO "${BASE}/SHA256SUMS"
grep "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz" SHA256SUMS | sha256sum -c -
```

Expected result: the checksum line ends with `OK`.

Extract the package:

```bash
tar -xzf "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
cd "litearm-robot-client-${VERSION}-linux-x86_64-py311"
```

If your organization provides packages through a private channel, use the URL and checksum file supplied by LiteArm support instead of the public release URL.

## 4. Install

Run the installer as root:

```bash
sudo ./install.sh
```

The installer:

- Creates the `litearm` system user and adds it to `dialout` and `video`.
- Installs the application under `/opt/litearm-robot-client/<version>`.
- Creates `/etc/litearm` for configuration and `/var/lib/litearm` for datasets, calibration, and logs.
- Installs `/usr/local/bin/litearm`.
- Installs the `litearm-robot-client.service` systemd unit and enables it.
- Does not start the service and does not ask for credentials.

The service unit grants `CAP_NET_RAW` so the client can use SocketCAN for a LiteGrip gripper.

## 5. Configure

Run the setup wizard as root:

```bash
sudo litearm setup
```

The wizard asks for:

| Field | Notes |
| --- | --- |
| Device ID | The robot ID registered on the platform. |
| MQTT host and port | Use the values from the device registration page. The current release uses port 1883. |
| MQTT username and password | Entered without echo and written to `/etc/litearm/config.local.json` with mode 0600. |
| Gripper present | Select No for a seven-joint arm. Select Yes only when a LiteGrip is fitted. |
| Camera | `auto` is recommended; the client probes the V4L2 nodes when an operation connects. A by-id path is also accepted. |
| Dataset root | Defaults to `/var/lib/litearm/datasets`. |
| Calibration directory | Defaults to `/var/lib/litearm/calibration`. |
| Task instruction | The text used to train the remote-inference policy. Optional at setup. |
| Inference URL | The deployed inference service route prefix. Optional at setup. |
| Gripper payload | Only when motion is enabled during setup: the measured payload mass and centre of mass. |

The command writes:

```text
/etc/litearm/config.local.json      mode 0600, owner litearm
/etc/litearm/client.env             optional environment secrets, mode 0600
```

The wizard does not print the MQTT password. It refuses to write a configuration when the camera cannot be resolved, or when the resulting configuration does not decode with the client schema. The doctor checks the serial device separately.

The wizard configures the `wrist` camera only. For a dual-camera deployment or the teleoperation record mode, add the `front` camera with an explicit by-id selector; `auto` is single-camera only.

By default the wizard keeps the motion gates off: `robot.enable_on_startup`, `robot.enable_on_connect`, and `inference.allow_remote_motion` are false. Complete the safety check in step 8 first. Then enable the gates with the same values:

```bash
sudo litearm setup --enable-motion
```

For a robot with a LiteGrip, measure the payload first, then pass the values or
answer the prompts:

```bash
sudo litearm setup --enable-motion \
  --startup-payload-mass-kg 0.6 \
  --startup-payload-com 0.0 0.0 0.03
```

The wizard writes `robot.gripper_enable_on_connect` together with the arm
enable flags, so the arm and gripper always enable as one motion group. The
client applies the configured payload at startup while the arm is disabled and
verifies the readback before enabling.

Enabling startup hold energizes the arm immediately on the next service start. Keep the workspace clear and the physical emergency stop reachable.

For a gripperless arm, answer No to the gripper question. The client then exposes `joint1.pos` through `joint7.pos` and omits every LiteGrip operation.

### Teleoperation record mode

The wizard writes the legacy single-camera drag mode (`litearm_echo` with
`dataset.action_source=previous_state`). The default collection mode records an
upstream isomorphic teleoperation process instead. It adds the
`collection_robot` and `collection_teleop` sections and requires
`dataset.action_source=current_action` and `robot.enable_on_startup=false`.
Follow the [configuration reference](configuration.md#full-collection-example)
to add the sections and the [data collection usage guide](data-collection.md)
to start the upstream teleoperation. **Do not** rerun `litearm setup` after
applying that configuration; the wizard rewrites the drag-mode defaults.
For the legacy single-arm drag mode, see the
[single-arm drag collection guide](single-arm-collection.md).

### Arm maintenance

Stop the service before any arm command; it owns the serial port:

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm state
```

Commands:

- `state` reads the enable state, firmware mode, fault flags, joint angles, and payload.
- `reset` clears EMERGENCY and fault latches. Release the physical emergency stop and check the cause first.
- `enable` enables the arm; `home` moves to the zero pose and requires support.
- `payload <kg> <x> <y> <z>` sets the end-effector mass and centre of mass in the flange frame, in metres. Measure the values for a fitted gripper.

`litearm arm` refuses to run while the client service is active. Restart the service after maintenance:

```bash
sudo systemctl start litearm-robot-client
```

## 6. Verify

Run the doctor:

```bash
sudo litearm doctor
```

The doctor checks the host, package, configuration, service, serial port, cameras, CAN interface when configured, MQTT connectivity, the inference endpoint when configured, and free disk space. When `collection_robot` is configured, it also checks the pinned reference checkout, the bridge port, both camera selectors, and the gripper calibration source. It prints `PASS`, `WARN`, or `FAIL` for each check and exits non-zero on `FAIL`.

Expected result: every required check is `PASS`. Resolve `FAIL` items before starting motion. In the teleoperation record mode, start the upstream teleoperation and bridge before the doctor run so the bridge port check can pass. See [Troubleshooting](troubleshooting.md).

## 7. Start the service

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
litearm logs -f
```

Expected result: `status` reports `active (running)`, and the log shows the MQTT connection and the robot ID.

The service starts the client only. It does not command motion until the platform sends an operation. In the teleoperation record mode, start the upstream teleoperation and the record bridge before the platform connects a collection session; the client waits for a valid bridge frame and fails `teleop.connect` when the bridge is missing.

## 8. Confirm on the platform

1. Open the device page for the robot ID.
2. Confirm the device is online.
3. Open the video panes when the video stream is configured. The browser connects to the robot on TCP 8443 for `wrist` and 8444 for `front` in the teleoperation record mode.
4. Complete the safety check in [Safety](safety.md), then enable motion and restart:

   ```bash
   sudo litearm setup --enable-motion
   sudo systemctl restart litearm-robot-client
   ```

   With a LiteGrip, add `--startup-payload-mass-kg 0.6 --startup-payload-com 0.0 0.0 0.03` using the values you measured for that gripper.

   The arm energizes on restart. Keep the workspace clear and the physical emergency stop reachable.
5. Run the first operation at low speed and in an unrestricted workspace.
6. Confirm that the physical emergency stop remains reachable during the operation.

The platform software stop is not a physical emergency stop. See [Safety](safety.md).

## 9. Upgrade and roll back

Check for a new release:

```bash
sudo litearm update --check
```

Install the latest release:

```bash
sudo litearm update
```

Install a specific release, or return to the previous one:

```bash
sudo litearm update --version 0.1.1
sudo litearm rollback
```

An update downloads the package, verifies its checksum, installs it side by side under `/opt/litearm-robot-client/<version>`, switches the `current` symlink, and restarts the service. `/etc/litearm` and `/var/lib/litearm` are preserved.

If the release channel is private, set `LITEARM_RELEASE_TOKEN` in `/etc/litearm/client.env`.

## 10. Uninstall

```bash
sudo litearm uninstall
```

This stops and removes the service, the CLI, and the application directories. It keeps `/etc/litearm` and `/var/lib/litearm` so a later reinstall keeps the configuration and datasets.

To remove everything, including configuration and datasets:

```bash
sudo litearm uninstall --purge
```

**Do not** use `--purge` before exporting datasets that you still need.

## 11. Safety boundary

- Keep the physical emergency stop available during every live test.
- Start with low speed, low torque, and a restricted workspace.
- Confirm the payload mass and centre of mass before enabling a fitted gripper.
- Do not treat a software stop or an MQTT disconnect as a physical emergency stop.

See [Safety](safety.md) for the acceptance checklist.
