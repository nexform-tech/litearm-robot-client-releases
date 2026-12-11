English | [简体中文](README.zh-CN.md)

LiteArm Robot Client is the on-site service that connects LiteArm robot arms to the LiteArm cloud platform. It handles device registration over MQTT, isomorphic teleoperation recording, dataset upload, and remote inference. This repository publishes the portable Linux package and the customer documentation.

# LiteArm Robot Client

## Supported systems

| System | Status |
| --- | --- |
| Ubuntu 22.04 x86_64 | Validated baseline |
| Ubuntu 24.04 x86_64 | Validated in CI; run `litearm doctor` after install |
| Ubuntu 26.04 x86_64 | Validated in CI; run `litearm doctor` after install |

The package embeds Python 3.11. You do not need a system Python installation.

## Install

Download the latest package and checksums from the release page:

Set `VERSION` to the version shown on the release page. The example uses
`0.8.0`:

```bash
VERSION=0.8.0
BASE="https://github.com/nexform-tech/litearm-robot-client-releases/releases/download/v${VERSION}"
curl -fLO "${BASE}/litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
curl -fLO "${BASE}/SHA256SUMS"
grep "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz" SHA256SUMS | sha256sum -c -
tar -xzf "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
cd "litearm-robot-client-${VERSION}-linux-x86_64-py311"
sudo ./install.sh
```

Then configure and start the service:

```bash
sudo litearm setup
sudo litearm doctor
sudo systemctl enable --now litearm-robot-client
```

### Quick start without prompts

[`scripts/quickstart.sh`](scripts/quickstart.sh) (download it from this
repository) starts an installed client without the interactive setup wizard.
With an existing configuration it only runs `litearm doctor` and starts the
service:

```bash
sudo ./scripts/quickstart.sh
```

To provision a new machine, copy
[`scripts/quickstart.env.example`](scripts/quickstart.env.example) to a private
file, fill in the values from the device registration page, and run:

```bash
chmod 600 /root/litearm-quickstart.env
sudo ./scripts/quickstart.sh --env-file /root/litearm-quickstart.env
```

The script reads the password from stdin, writes the configuration with mode
0600, and leaves motion gates off unless you pass `--enable-motion` after the
safety check. It never prompts.

Read the [deployment guide](docs/deployment.md) before connecting hardware.

## Data collection

The default collection mode records an upstream isomorphic teleoperation
process. The upstream process owns both arms, the grippers, and the servo
loops; the client records the follower state, the leader target, and `wrist`
and `front` camera streams without opening the follower serial port or a
gripper CAN bus. Configure the mode and run a session with the
[data collection usage guide](docs/data-collection.md).

## Documentation

- [Documentation index](docs/index.md)
- [Deployment guide](docs/deployment.md)
- [Data collection usage guide](docs/data-collection.md)
- [Single-arm drag collection](docs/single-arm-collection.md)
- [Configuration reference](docs/configuration.md)
- [Operations](docs/operations.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Safety](docs/safety.md)

## Support

Collect a diagnostic bundle before contacting support:

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

The bundle redacts MQTT passwords, model tokens, and cloud credentials. Send it to your LiteArm support representative together with the client version printed by `litearm version`.

## License

Apache License 2.0. See [LICENSE](LICENSE).
