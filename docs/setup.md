English | [简体中文](setup.zh-CN.md)

This page points to the installation procedure for LiteArm Robot Client. The client is installed from a portable Linux package on a LiteArm robot host.

# Setup

Follow the [deployment guide](deployment.md). It covers prerequisites, package verification, installation, configuration, service startup, and the first platform check.

The short version, after downloading the release package:

```bash
sudo ./install.sh
sudo litearm setup
sudo litearm doctor
sudo systemctl enable --now litearm-robot-client
```

In 0.8.0, `litearm setup` exits with `configuration is invalid: KeyError: 'opencv'` and writes no file. Use the manual configuration steps in the [deployment guide](deployment.md).
