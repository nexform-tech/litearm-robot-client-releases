[English](operations.md) | 简体中文

本指南介绍 LiteArm Robot Client 的日常操作：服务控制、日志、升级、回滚、诊断和备份。假设客户端安装在 `/opt/litearm-robot-client`，并以 `litearm` 系统用户运行。

# 运维手册

## 1. 命令总览

| 命令 | 用途 | 需要 root |
| --- | --- | --- |
| `litearm version` | 输出已安装版本和平台信息。 | 否 |
| `litearm status` | 查看 systemd 服务状态。 | 否 |
| `litearm logs` | 输出最近的服务日志。 | 否 |
| `litearm doctor` | 检查主机、硬件、配置和连通性。 | 硬件检查需要 |
| `litearm setup` | 创建或更新 `/etc/litearm/config.local.json`。 | 是 |
| `litearm start` | 启动服务。 | 是 |
| `litearm stop` | 优雅停止服务。 | 是 |
| `litearm restart` | 重启服务。 | 是 |
| `litearm update` | 安装新版本。 | 是 |
| `litearm rollback` | 回到上一个已安装版本。 | 是 |
| `litearm diag` | 生成脱敏诊断包。 | 是 |
| `litearm uninstall` | 删除应用，保留配置和数据。 | 是 |

## 2. 服务控制

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
sudo systemctl restart litearm-robot-client
sudo systemctl stop litearm-robot-client
```

服务以 `litearm` 用户运行，附加组为 `dialout` 和 `video`，并带有 `CAP_NET_RAW` 以使用 SocketCAN。日志写入 journald。

**不要**对客户端进程使用 `kill -9`。强制终止可能让机械臂失去受控保持。使用 `litearm stop` 或 `systemctl stop`。

遥操录制模式下，`teleop.stop_recording` 会在相机视频编码完成前返回。停止服务、断开或上传之前，先等待
`Encoded N video(s) for episode` 日志。强制停止会丢失仍在编码队列中的视频。

## 3. 日志

```bash
litearm logs
litearm logs -f
litearm logs --since "2026-12-03 14:00"
```

`litearm logs` 封装 `journalctl -u litearm-robot-client`。如果当前账号没有 journal 访问权限，执行 `sudo litearm logs`。服务启动失败时，journal 会显示进入 MQTT 监听之前的启动错误。

## 4. 升级与回滚

```bash
sudo litearm update --check
sudo litearm update
sudo litearm update --version 0.1.1
sudo litearm rollback
```

升级流程：

1. 解析目标版本。
2. 下载安装包和 `SHA256SUMS`。
3. 校验 SHA-256。
4. 把新版本安装到 `/opt/litearm-robot-client/<version>`。
5. 切换 `current` 软链接。
6. 重启服务。

`/etc/litearm` 下的配置和 `/var/lib/litearm` 下的数据不会修改。上一个版本会保留，供 `rollback` 切回。

发布渠道是私有的时候，在 `/etc/litearm/client.env` 中设置 `LITEARM_RELEASE_TOKEN`。该文件存在时，服务单元会加载它。

## 5. 诊断

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

诊断包包含：

- `litearm version` 输出。
- `litearm doctor` 输出。
- 脱敏后的客户端配置。
- 最近的服务日志。
- USB、串口、视频和 CAN 设备摘要。

配置 `collection_robot` 时，doctor 输出还会覆盖固定的参考检出、桥端口、两路相机 selector 和夹爪标定来源。

诊断包不包含 MQTT 密码、模型 Token、对象存储密钥或带签名的 URL。发送到组织外部之前请先检查压缩包内容。

## 6. 备份与恢复

备份配置和数据：

```bash
sudo tar -czf /tmp/litearm-backup.tar.gz -C / \
  etc/litearm var/lib/litearm
```

重新安装后在同一台主机恢复：

```bash
sudo systemctl stop litearm-robot-client
sudo tar -xzf /tmp/litearm-backup.tar.gz -C /
sudo chown -R litearm:litearm /etc/litearm /var/lib/litearm
sudo systemctl start litearm-robot-client
```

**不要**未经核对设备 ID、标定和负载参数，就把另一台机器人的备份恢复到生产主机。

## 7. 文件布局

| 路径 | 用途 |
| --- | --- |
| `/opt/litearm-robot-client/<version>` | 已安装的应用和虚拟环境。 |
| `/opt/litearm-robot-client/current` | 指向当前版本的软链接。 |
| `/etc/litearm/config.local.json` | 客户端配置，权限 0600。 |
| `/etc/litearm/client.env` | 可选的环境变量密钥，权限 0600。 |
| `/var/lib/litearm/datasets` | 已录制数据集。 |
| `/var/lib/litearm/calibration` | 每台设备独立的标定文件。 |
| `/var/lib/litearm/logs` | 客户端日志文件。 |
| `/usr/local/bin/litearm` | 命令行入口。 |
| `/etc/systemd/system/litearm-robot-client.service` | 服务单元。 |

## 8. 安全

- 保持 `/etc/litearm/config.local.json` 和 `client.env` 权限为 0600。
- 把机器人主机放在可信网络或 VPN 中。当前版本通过 1883 端口连接 MQTT Broker。
- 只允许使用视频流的操作员网络访问 TCP 8443 和 8444。
- 遥操录制桥保持在 `127.0.0.1:17449`，不要把桥端口暴露到网络。
- 不要以 `root` 运行客户端。
- 未经检查内容，不要把诊断包发送到组织外部。
