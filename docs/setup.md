English | [简体中文](setup.zh-CN.md)

This page points to the installation procedure for LiteArm Robot Client. The client is installed from a portable Linux package on a LiteArm robot host.

# Setup

Follow the [deployment guide](deployment.md). It covers prerequisites, package verification, installation, configuration, service startup, and the first platform check.

The setup wizard covers the single-camera drag mode; see the [single-arm drag collection guide](single-arm-collection.md) for that workflow. For the default isomorphic teleoperation collection mode, continue with the [data collection usage guide](data-collection.md) after installation.

The short version, after downloading the release package:

```bash
sudo ./install.sh
sudo litearm setup
sudo litearm doctor
sudo systemctl enable --now litearm-robot-client
```
