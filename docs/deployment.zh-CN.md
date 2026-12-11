[English](deployment.md) | 简体中文

本指南介绍如何从一台全新的 Ubuntu 主机开始，把 LiteArm Robot Client 安装、配置并运行到平台可见的状态。面向有机器人物理访问权限的现场工程师和集成商。

# 部署指南

## 1. 开始之前

需要准备：

- 一台 LiteArm 机械臂，固件版本在本次 Release 支持范围内。用 `litearm version` 和 Release Notes 核对。
- 一个 USB 腕部相机。默认选择器是 `auto`，按 USB 身份解析相机。
- LiteGrip 夹爪仅在机器人确实安装时使用。无夹爪机械臂使用七个关节字段。
- 每次上电测试时，物理急停必须在可触及范围内。
- 一台 Ubuntu 22.04、24.04 或 26.04 x86_64 主机，并具备 `sudo`。
- LiteArm 云平台分配的设备 ID 和 MQTT 凭据。
- 到 MQTT Broker 和数据集对象存储的出站网络。使用远程推理时，还需要到推理服务的出站网络。
- 使用视频流时，操作员浏览器到机器人 TCP 8443 的入站网络。

**不要**在已经运行其他机器人客户端并占用串口的主机上安装。先停止其他客户端。

## 2. 准备主机

安装客户端使用的系统包：

```bash
sudo apt-get update
sudo apt-get install -y ffmpeg curl libgl1
# Ubuntu 24.04 及以后版本重命名了 GLib 运行时包。
if apt-cache show libglib2.0-0t64 >/dev/null 2>&1; then
  sudo apt-get install -y libglib2.0-0t64
else
  sudo apt-get install -y libglib2.0-0
fi
```

如果机器人安装了 LiteGrip 夹爪，再安装 SocketCAN 工具：

```bash
sudo apt-get install -y can-utils
```

连接机械臂和相机，确认设备存在：

```bash
ls -l /dev/ttyACM0
ls -l /dev/video0
```

机械臂通常是 `/dev/ttyACM0`。相机路径按 USB 身份解析，即使设备在 `/dev/video0` 和 `/dev/video2` 之间变化，也不需要修改配置。

连接 LiteGrip 后，在配置客户端前确认 SocketCAN 接口：

```bash
ip -br link
```

夹爪通常显示为 `can0`；部分主机会枚举为 `can1` 或更高。把这里显示的名称写入 `robot.gripper_channel`。接口必须为 UP。若为 DOWN，用配置的比特率拉起：

```bash
sudo ip link set can1 up type can bitrate 1000000
```

客户端不会拉起该接口，也不会持久化该设置；请把拉起命令加入主机的开机配置。

**不要**在机械臂处于急停或故障状态时启动客户端。启动服务前先释放物理急停。

## 3. 下载并校验安装包

从同一个 Release 下载安装包和校验文件。把 `VERSION` 设为 Release 页面显示的版本；示例使用 `0.8.0`：

```bash
VERSION=0.8.0
BASE="https://github.com/nexform-tech/litearm-robot-client-releases/releases/download/v${VERSION}"
curl -fLO "${BASE}/litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
curl -fLO "${BASE}/SHA256SUMS"
grep "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz" SHA256SUMS | sha256sum -c -
```

预期结果：校验行以 `OK` 结尾。

解压安装包：

```bash
tar -xzf "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
cd "litearm-robot-client-${VERSION}-linux-x86_64-py311"
```

如果贵司通过私有渠道获取安装包，请使用 LiteArm 支持人员提供的 URL 和校验文件。

## 4. 安装

以 root 运行安装脚本：

```bash
sudo ./install.sh
```

安装脚本会：

- 创建 `litearm` 系统用户，并加入 `dialout` 和 `video` 组。
- 把应用安装到 `/opt/litearm-robot-client/<version>`。
- 创建 `/etc/litearm` 存放配置，`/var/lib/litearm` 存放数据集、标定和日志。
- 安装 `/usr/local/bin/litearm`。
- 安装并启用 `litearm-robot-client.service`。
- 不启动服务，也不询问凭据。

服务单元授予 `CAP_NET_RAW`，以便 LiteGrip 夹爪使用 SocketCAN。

## 5. 配置

以 root 运行配置向导：

```bash
sudo litearm setup
```

向导会询问：

| 字段 | 说明 |
| --- | --- |
| 设备 ID | 平台注册的机器人 ID。 |
| MQTT 主机和端口 | 使用设备注册页提供的值。当前版本使用 1883 端口。 |
| MQTT 用户名和密码 | 密码不回显，写入 `/etc/litearm/config.local.json`，权限 0600。 |
| 是否安装夹爪 | 七关节机械臂选 No。只有确实安装 LiteGrip 时才选 Yes。 |
| 相机 | 推荐 `auto`，也接受 by-id 路径。 |
| 数据集根目录 | 默认 `/var/lib/litearm/datasets`。 |
| 标定目录 | 默认 `/var/lib/litearm/calibration`。 |
| 任务指令 | 训练远程推理策略时使用的文本。可在配置时留空。 |
| 推理 URL | 已部署推理服务的 route prefix。可在配置时留空。 |
| 夹爪负载 | 仅在配置时开启运动的情况下询问：实测的负载质量和质心。 |

命令会写入：

```text
/etc/litearm/config.local.json      权限 0600，属主 litearm
/etc/litearm/client.env             可选的环境变量密钥，权限 0600
```

向导不会打印 MQTT 密码。相机无法解析，或生成的配置无法按客户端 schema 解码时，向导会拒绝写入配置。0.8.0 中，合法的 OpenCV 相机配置也会被报为 `configuration is invalid: KeyError: 'opencv'`；见下面的手工配置步骤。串口由 doctor 单独检查。

默认情况下，向导保持运动门控关闭：`robot.enable_on_startup`、`robot.enable_on_connect` 和
`inference.allow_remote_motion` 都是 false。先完成第 8 步的安全检查，再用相同参数开启：

```bash
sudo litearm setup --enable-motion
```

有 LiteGrip 的机器人先测量负载，然后传入数值或按提示输入：

```bash
sudo litearm setup --enable-motion \
  --startup-payload-mass-kg 0.6 \
  --startup-payload-com 0.0 0.0 0.03
```

向导会把 `robot.gripper_enable_on_connect` 与机械臂使能开关一起写入，确保机械臂和夹爪作为一个运动组同时使能。客户端启动时会在机械臂未使能的状态下应用配置的负载，并在使能前校验回读值。

开启启动保持后，下一次服务启动会立即使能机械臂。保持工作区无人，物理急停可触及。

无夹爪机械臂在夹爪问题中选 No。客户端随后暴露 `joint1.pos` 到 `joint7.pos`，并省略所有 LiteGrip 操作。

### 向导失败时的手工配置

0.8.0 中，`litearm setup` 会以 `configuration is invalid: KeyError: 'opencv'` 退出，且不写文件。按[配置参考](configuration.zh-CN.md)手工创建 `/etc/litearm/config.local.json`，然后设置属主和权限：

```bash
sudo chown litearm:litearm /etc/litearm/config.local.json
sudo chmod 0600 /etc/litearm/config.local.json
```

安装 LiteGrip 时，保持且只保持一个标定来源（`robot.gripper_mount` 或 `robot.gripper_calibration_path`），并把 `robot.gripper_channel` 设为第 2 步确认的接口。服务启动路径能正常解码同一份文件；失败只发生在 setup 和 doctor 的解码路径。

### 机械臂维护

执行任何机械臂命令前先停止服务，串口只能由一个进程占用：

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm state
```

命令：

- `state`：读取使能状态、固件模式、故障位、关节角和负载参数。
- `reset`：清除 EMERGENCY 和故障锁存。先释放物理急停并确认原因。
- `enable`：使能机械臂；`home`：回到零位（会运动，先扶稳）。
- `payload <kg> <x> <y> <z>`：设置法兰坐标系下的末端负载质量和质心，单位为米。安装夹爪时必须实测。

客户端服务运行期间，`litearm arm` 会拒绝执行。维护完成后重启服务：

```bash
sudo systemctl start litearm-robot-client
```

## 6. 自检

运行 doctor：

```bash
sudo litearm doctor
```

doctor 会检查主机、安装包、配置、服务、串口、相机、按需检查 CAN 接口、MQTT 连通性、按需检查推理端点，以及磁盘剩余空间。每项输出 `PASS`、`WARN` 或 `FAIL`，出现 `FAIL` 时退出码非零。

预期结果：所有必需项都是 `PASS`。0.8.0 中，合法的 OpenCV 相机配置可能让 `configuration decode` 报 `KeyError: 'opencv'`；若 `litearm logs` 显示服务已加载配置并连接 MQTT，可继续。其余 `FAIL` 必须在启动运动前解决。参见[故障排查](troubleshooting.zh-CN.md)。

## 7. 启动服务

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
litearm logs -f
```

预期结果：`status` 显示 `active (running)`，日志显示 MQTT 连接和机器人 ID。

服务只启动客户端。平台下发操作之前，客户端不会主动发送运动指令。

## 8. 在平台确认

1. 打开机器人 ID 对应的设备页面。
2. 确认设备在线。
3. 配置了视频流时，打开视频窗格。浏览器通过 TCP 8443 连接机器人。首次连接前，在浏览器打开 `https://<robot-host>:8443/` 并接受自签名证书；主机地址必须能被浏览器访问。
4. 完成[安全说明](safety.zh-CN.md)中的检查，然后开启运动门控并重启：

   ```bash
   sudo litearm setup --enable-motion
   sudo systemctl restart litearm-robot-client
   ```

   若 `litearm setup --enable-motion` 以 `configuration is invalid: KeyError: 'opencv'` 退出，改为在 `/etc/litearm/config.local.json` 中把 `robot.enable_on_startup`、`robot.enable_on_connect` 和 `inference.allow_remote_motion` 设为 `true`，然后重启服务。

   重启后机械臂会使能。保持工作区无人，物理急停可触及。
5. 在空旷工作区以低速执行第一次操作。
6. 操作过程中确认物理急停始终可触及。

平台软件停止不是物理急停。参见[安全说明](safety.zh-CN.md)。

## 9. 升级与回滚

检查新版本：

```bash
sudo litearm update --check
```

安装最新版本：

```bash
sudo litearm update
```

安装指定版本，或回到上一个版本：

```bash
sudo litearm update --version 0.8.0
sudo litearm rollback
```

升级会下载安装包、校验、把新版本并行安装到 `/opt/litearm-robot-client/<version>`、切换 `current` 软链接并重启服务。`/etc/litearm` 和 `/var/lib/litearm` 会保留。

如果发布渠道是私有的，在 `/etc/litearm/client.env` 设置 `LITEARM_RELEASE_TOKEN`。

## 10. 卸载

```bash
sudo litearm uninstall
```

停止并删除服务、CLI 和应用目录。保留 `/etc/litearm` 和 `/var/lib/litearm`，以后重新安装时配置和数据集仍然存在。

连同配置和数据集一起删除：

```bash
sudo litearm uninstall --purge
```

**不要**在导出仍需要的数据集之前使用 `--purge`。

## 11. 安全边界

- 每次实机测试时保持物理急停可触及。
- 从低速、低扭矩和受限工作区开始。
- 安装夹爪前确认负载质量和质心。
- 不要把软件停止或 MQTT 断连当作物理急停。

验收清单见[安全说明](safety.zh-CN.md)。
