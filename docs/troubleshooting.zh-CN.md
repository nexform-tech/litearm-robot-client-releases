[English](troubleshooting.md) | 简体中文

本指南把常见现场现象对应到原因和处理动作。先运行 `sudo litearm doctor` 和 `litearm logs`，多数问题可以直接从输出确认。

# 故障排查

## 1. 安装

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `install.sh` 提示不支持的系统 | 不是 Ubuntu 或不是 x86_64 | 使用 Ubuntu 22.04、24.04 或 26.04 x86_64。 |
| 安装过程中出现 `Permission denied` | 没有以 root 运行 | 执行 `sudo ./install.sh`。 |
| `No space left on device` | 安装包和虚拟环境约需 3 GB | 清理 `/opt` 和 `/var` 空间后重试。 |
| `litearm: command not found` | 安装未完成 | 查看安装输出，重新执行 `sudo ./install.sh`。 |

## 2. 串口与机械臂

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `/dev/ttyACM0` 不存在 | USB 线、供电或驱动 | 检查线缆和机械臂供电后重新插拔。使用支持数据传输的线缆。 |
| 串口出现 `Permission denied` | 服务用户不在 `dialout` 组 | 执行 `sudo usermod -aG dialout litearm`，然后重启服务。 |
| 机械臂无法使能 | 急停或故障锁存 | 释放物理急停。固件报告锁存故障时，停止服务并执行 `sudo litearm arm reset`；不要未确认原因就清除锁存。 |
| 机械臂保持但不运动 | 采集正在进行，或远程运动被禁用 | 采集和推理互斥。检查 `inference.allow_remote_motion` 和当前操作状态。 |
| USB 断连后机械臂下落 | 固件看门狗触发 | 重新连接 USB，读取机械臂状态，清除故障后再使能。 |
| 夹爪无法连接；doctor 报 `CAN ... down or missing` | `robot.gripper_channel` 不是实际 SocketCAN 接口，或接口未启用 | 运行 `ip -br link`，把 `robot.gripper_channel` 设为实际名称，并拉起接口：`sudo ip link set <name> up type can bitrate 1000000`。 |

## 3. 相机与视频

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `wrist` 相机无法解析 | 没有 `/dev/video*`，或相机被占用 | 执行 `ls -l /dev/video*`。关闭其他相机程序，重新插拔相机。 |
| 重启后相机序号变化 | 序号不稳定 | 使用 `index_or_path: "auto"` 或 `/dev/v4l/by-id/...` 路径。 |
| 视频窗格黑屏 | 防火墙、证书或网络 | 放行 TCP 8443 入站，在浏览器中信任机器人证书，确认浏览器能访问机器人主机。 |
| 平台没有视频流 | `video_streams` 为空，或相机名称不一致 | 确认 `video_streams.left_wrist_camera`，然后重启服务。 |

## 4. MQTT 与平台

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `Connected with result code 5` | Broker 拒绝凭据 | 从设备注册页重新复制用户名和密码。 |
| 客户端每隔几秒重连 | 另一个客户端使用了相同 Client ID | 停止另一个客户端。每个机器人 ID 只能有一个活动连接。 |
| 平台显示设备离线 | 服务停止、MQTT 断开或机器人 ID 错误 | 运行 `litearm status` 和 `litearm logs`。确认 `mqtt.robot_id` 等于 `robot.id`。 |
| 平台命令超时 | 出站防火墙或 Broker DNS | 确认到 Broker 主机和端口的出站网络。 |

## 5. 推理

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| prepare 报健康检查失败 | 推理 URL 或网络 | 在机器人主机上访问 `<url>/health`。使用 route prefix，不要使用 dashboard 地址。 |
| prepare 报任务指令错误 | 任务文本为空 | 把 `inference.task_instruction` 设为训练文本。 |
| 动作因过期被拒绝 | 推理延迟超过 `max_action_age_s` | 降低 `control_hz`、增大 `action_chunk_execute_steps`，或与 LiteArm 支持人员评估时效上限。 |
| 动作因变化量限制被拒绝 | 模型输出与当前姿态差异过大 | 让机械臂接近训练初始姿态，或与 LiteArm 支持人员评估 `max_arm_delta_rad`。未经安全评审不要提高限制。 |
| 模型返回 HTTP 401 或 403 | 模型 Token 缺失或过期 | 把当前 Token 写入 `/etc/litearm/client.env` 中 `inference.auth_token_env` 指定的变量，然后重启。 |

## 6. 服务与日志

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 服务启动后立即退出 | 配置无效或设备缺失 | `litearm logs` 显示启动错误。运行 `litearm doctor`。 |
| doctor 报告 `configuration decode` 失败 | 配置中存在未知字段或无效组合 | 对照已安装版本的[配置参考](configuration.zh-CN.md)。安装夹爪时提供启动负载值，并保持机械臂和夹爪使能开关一致。 |
| doctor 仅报 `configuration decode: KeyError: 'opencv'` | 0.8.0 的 doctor 在注册 OpenCV 相机类型之前解码；服务启动路径没有该缺口 | 若 `litearm logs` 显示服务已加载配置并连接 MQTT，可继续。其他 decode 错误仍按配置缺陷处理。 |
| `litearm setup` 以 `configuration is invalid: KeyError: 'opencv'` 退出且不写文件 | 0.8.0 的 setup 通过与 doctor 相同的、未注册 OpenCV 相机类型的路径解码配置 | 按[配置参考](configuration.zh-CN.md)手工创建 `/etc/litearm/config.local.json`，设置权限 0600、属主 `litearm` 后继续。服务启动路径能解码同一份文件。 |
| configuration decode 报 `configure exactly one gripper calibration source` | 已安装 LiteGrip，但 `robot.gripper_mount` 和 `robot.gripper_calibration_path` 都未设置 | 二选一：没有实测文件时设 `gripper_mount`（`normal` 或 `reverse`）；有实测 JSON 时设 `gripper_calibration_path`。 |
| 服务无法访问串口 | 另一个进程占用了 `/dev/ttyACM0` | 停止另一个客户端。串口只能由一个进程占用。 |
| 录制过程中磁盘写满 | 数据集目录位于小分区 | 把 `dataset.root` 指向更大的磁盘，或归档数据集。 |

## 7. 诊断包

上面的表格无法解决时：

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

把诊断包、客户端版本和故障发生的大致时间一起发送。诊断包会脱敏密码、Token 和云凭据。
