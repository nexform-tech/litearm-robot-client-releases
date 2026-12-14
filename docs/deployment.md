English | [简体中文](deployment.zh-CN.md)

This guide takes a LiteArm robot host from a fresh Ubuntu installation to a running LiteArm Robot Client service that the platform can see. It is written for field engineers and integrators who have physical access to the robot.

# Deployment guide

## 1. Before you start

You need:

- A LiteArm arm with the firmware supported by the release. Check `litearm version` and the release notes.
- One USB camera for the wrist view. The default selector is `auto`, which resolves the camera by USB identity.
- A LiteGrip gripper only when the robot has one. A gripperless arm uses seven joint fields.
- A physical emergency stop within reach during every powered test.
- An Ubuntu 22.04, 24.04, or 26.04 x86_64 host with `sudo`.
- The device ID and MQTT credentials issued by the LiteArm cloud platform.
- Outbound network access to the MQTT broker and the dataset object store. If remote inference is used, outbound access to the inference service URL.
- Inbound TCP 8443 from operator browsers when the video stream is used.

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
ls -l /dev/video0
```

The arm normally appears as `/dev/ttyACM0`. The camera path is resolved by USB identity, so it can move between `/dev/video0` and `/dev/video2` without changing the configuration.

With a LiteGrip connected, confirm the SocketCAN interface before configuring the client:

```bash
ip -br link
```

The gripper normally appears as `can0`; some hosts enumerate it as `can1` or higher. Use the name shown here for `robot.gripper_channel`. The interface must be up. If it is down, bring it up with the configured bitrate:

```bash
sudo ip link set can1 up type can bitrate 1000000
```

The client does not bring up the interface or persist this setting; add the bring-up to your host's boot configuration.

**Do not** run the client while the arm is in an emergency-stop or fault state. Release the physical emergency stop before starting the service.

## 3. Download and verify the package

Download the release artifact and the checksum file from the same release. Set
`VERSION` to the version shown on the release page; the example uses `0.8.0`:

```bash
VERSION=0.8.0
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
| Camera | `auto` is recommended. A by-id path is also accepted. |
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

The wizard does not print the MQTT password. It refuses to write a configuration when the camera cannot be resolved, or when the resulting configuration does not decode with the client schema. In 0.8.0 it also rejects a valid OpenCV camera configuration with `configuration is invalid: KeyError: 'opencv'`; see the manual configuration steps below. The doctor checks the serial device separately.

By default the wizard keeps the motion gates off: `robot.enable_on_startup`, `robot.enable_on_connect`, and `inference.allow_remote_motion` are false. Complete the safety check in step 8 first. Then enable the gates with the same values:

```bash
sudo litearm setup --enable-motion
```

For a robot with a LiteGrip, measure the payload first, then pass the values or answer the prompts:

```bash
sudo litearm setup --enable-motion \
  --startup-payload-mass-kg 0.6 \
  --startup-payload-com 0.0 0.0 0.03
```

The wizard writes `robot.gripper_enable_on_connect` together with the arm enable flags, so the arm and gripper always enable as one motion group. The client applies the configured payload at startup while the arm is disabled and verifies the readback before enabling.

Enabling startup hold energizes the arm immediately on the next service start. Keep the workspace clear and the physical emergency stop reachable.

For a gripperless arm, answer No to the gripper question. The client then exposes `joint1.pos` through `joint7.pos` and omits every LiteGrip operation.

### Manual configuration when the wizard fails

In 0.8.0, `litearm setup` exits with `configuration is invalid: KeyError: 'opencv'` and writes no file. Create `/etc/litearm/config.local.json` manually from the [configuration reference](configuration.md), then set ownership and mode:

```bash
sudo chown litearm:litearm /etc/litearm/config.local.json
sudo chmod 0600 /etc/litearm/config.local.json
```

For a fitted LiteGrip, keep exactly one calibration source (`robot.gripper_mount` or `robot.gripper_calibration_path`) and set `robot.gripper_channel` to the interface from step 2. The service startup path decodes the same file; the failure is specific to the setup and doctor decode path.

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

The doctor checks the host, package, configuration, service, serial port, camera, CAN interface when configured, MQTT connectivity, the inference endpoint when configured, and free disk space. It prints `PASS`, `WARN`, or `FAIL` for each check and exits non-zero on `FAIL`.

Expected result: every required check is `PASS`. On 0.8.0, a valid OpenCV camera configuration may make `configuration decode` report `KeyError: 'opencv'`; if `litearm logs` shows the service loaded the configuration and connected to MQTT, continue. Resolve every other `FAIL` before starting motion. See [Troubleshooting](troubleshooting.md).

## 7. Start the service

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
litearm logs -f
```

Expected result: `status` reports `active (running)`, and the log shows the MQTT connection and the robot ID.

The service starts the client only. It does not command motion until the platform sends an operation.

## 8. Confirm on the platform

1. Open the device page for the robot ID.
2. Confirm the device is online.
3. Open the video pane when the video stream is configured. The browser connects to the robot on TCP 8443. Before the first connection, open `https://<robot-host>:8443/` in the browser and accept the self-signed certificate; use a host that the browser can reach.
4. Complete the safety check in [Safety](safety.md), then enable motion and restart:

   ```bash
   sudo litearm setup --enable-motion
   sudo systemctl restart litearm-robot-client
   ```

   If `litearm setup --enable-motion` exits with `configuration is invalid: KeyError: 'opencv'`, set `robot.enable_on_startup`, `robot.enable_on_connect`, and `inference.allow_remote_motion` to `true` in `/etc/litearm/config.local.json` instead, then restart the service.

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
sudo litearm update --version 0.8.0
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
