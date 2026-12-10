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

## 3. 相机与视频

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `wrist` 相机无法解析 | `auto` 没有找到可用的 V4L2 彩色节点，或相机被占用 | 执行 `ls -l /dev/video*`，确认没有其他程序占用相机，并运行 `sudo litearm doctor`。重新插拔相机并重启服务。 |
| `front` 相机无法解析 | 双相机 selector 仍是 `auto` 或未配置 | 为每路相机设置显式且不同的 `index_or_path`。`auto` 只适用于单相机。 |
| 重启后相机序号变化 | 序号不稳定 | 使用 `index_or_path: "auto"`，客户端会在操作连接时重新识别；或使用 `/dev/v4l/by-id/...` 路径。双相机时每路各用一个 by-id 路径。 |
| 相机能打开但每一帧都是黑屏或无法读取 | UVC 设备协商到了 OpenCV 无法出流的像素格式 | 把 `robot.camera_fourcc` 设为相机支持的格式，例如 `YUYV`，然后重启服务。保持 `null` 时由 `auto` 依次尝试 YUYV、MJPG 和驱动默认格式。 |
| 视频窗格黑屏 | 防火墙、证书或网络 | 放行 TCP 8443 和 8444 入站，在浏览器中信任机器人证书，确认浏览器能访问机器人主机。 |
| 平台没有视频流 | `video_streams` 为空，或相机名称不一致 | 确认窗格条目后重启服务。遥操录制模式的默认窗格是 `left_wrist_camera`（8443）和 `head_camera`（8444）。 |
| 第二个视频窗格不出现 | `video_streams` 只有第一条 URL，或窗格名不一致 | 添加两条 URL，或让客户端从旧的单条配置推导第二个端口。用 `video_stream.camera_slots` 覆盖窗格名。 |

## 4. 数据采集

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `teleop.connect` 返回 400，日志提示 record stream 未就绪 | 上游遥操或桥未运行，或从臂未跟随 | 以固定版本启动上游 master、follower GUI 和桥，确认稳定跟随后重试。 |
| `teleop.connect` 约 10 秒后返回 400 | 桥锁存了中断，例如 `teleop_stopped` | 查看客户端日志中的 reason。重启桥和上游遥操；不要只重新点击“启动遥操”。 |
| 日志报告 upstream SHA 不匹配 | 上游遥操不是 commit `975e337` | 以固定版本重启上游进程，并重启桥。 |
| 日志报告参考 commit 不匹配 | `reference_root` 指向了错误的检出 | 把 `reference_root` 指向固定的 `lerobot_robot_litearm` 检出，然后重启服务。 |
| 录制中 episode 被丢弃 | 桥帧过期、从臂 fault、watchdog 或夹爪无效 | recorder 会中止且不保存半截 episode。处理桥状态，发送 `teleop.disconnect`，再重新连接。 |
| `teleop.stop_recording` 超时 | 视频编码队列满，或回退到 PyAV 编码 | 检查 `ffmpeg`、视频目录权限和磁盘空间。断开或上传前等待 `Encoded` 日志。 |
| `teleop.upload` 返回 409 | 采集会话仍然存在 | 发送 `teleop.disconnect`，等待 `idle` 后再上传。 |
| 上传失败并提示 `Dataset validation failed` | 数据集没有 episode 数据、缺少 `meta/info.json`，或帧数为零 | 至少完整录制一条 episode，等待 `Encoded` 日志，再发送 `teleop.disconnect` 后重试上传。 |
| `inference.prepare` 返回 400 | 遥操桥仍在 17449 监听 | 先停止上游遥操。采集和推理不能同时运行。 |

### 单臂零重力

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 连接时报 `passive_recording requires robot.enable_on_connect=false` | `teleop.passive_recording=true` 与 `enable_on_connect=true` 同时存在 | 把 `passive_recording` 改为 `false` 并重启服务。 |
| 连接成功，但机械臂保持姿态不浮起 | `zero_gravity_on_collection` 或 `enable_on_connect` 为 `false`，或修改后没有重启服务 | 两项都设为 `true`，重启服务，并确认日志出现 `zero-gravity drag-teach active`。 |
| 夹爪很硬，用手开不动 | `gripper_enable_on_connect=true` 在运行位置伺服；禁用电机也不能自由拖动 | 零重力模式下设为 `false`，并确认日志出现 `LiteGrip free mode active`。 |
| 自由模式下夹爪仍然很硬 | LiteGrip 故障、过温，或减速箱机械阻力 | 检查 `litearm logs` 是否报 LiteGrip 故障；没有故障时剩余阻力来自机械结构。 |

完整配置和启动顺序见[单臂拖拽采集使用指南](single-arm-collection.zh-CN.md)。

### 桥锁存原因

参考桥在发布过一组有效配对后，会保留第一次中断原因。客户端会看到 `valid=false` 和具体 reason；`teleop.connect` 会等待 `first_frame_timeout_s`（默认 10 秒）后返回 400。

| 桥 reason | 操作 |
| --- | --- |
| `teleop_stopped` | 停止上游从臂 GUI，重启桥和上游遥操，重新启动遥操并确认稳定跟随。不要在已锁存的桥上只点一次“启动遥操”。 |
| `follower_disconnect_requested` | 重新连接并使能从臂后重启桥。 |
| `emergency_stop_requested` | 解除急停，按上游流程复位机械臂，然后重启桥。 |
| `arm_settings_changed` | 按上游流程退出 GUI，按新的角色、地址、端口或 `arm_id` 重启桥。 |

桥重新发布有效 `record_info` 和 `record_status` 配对后，平台可以重试 `teleop.connect`。

## 5. MQTT 与平台

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `Connected with result code 5` | Broker 拒绝凭据 | 从设备注册页重新复制用户名和密码。 |
| 客户端每隔几秒重连 | 另一个客户端使用了相同 Client ID | 停止另一个客户端。每个机器人 ID 只能有一个活动连接。 |
| 平台显示设备离线 | 服务停止、MQTT 断开或机器人 ID 错误 | 运行 `litearm status` 和 `litearm logs`。确认 `mqtt.robot_id` 等于 `robot.id`。 |
| 平台命令超时 | 出站防火墙或 Broker DNS | 确认到 Broker 主机和端口的出站网络。 |

## 6. 推理

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| prepare 报健康检查失败 | 推理 URL 或网络 | `gr00t_http` 在机器人主机上访问 `<url>/health`。HTTP MessagePack 传输的 prepare 只检查 TCP，确认主机和端口，并使用 route prefix，不要使用 dashboard 地址。 |
| prepare 报任务指令错误 | 任务文本为空 | 把 `inference.task_instruction` 设为训练文本。 |
| 动作因过期被拒绝 | 推理延迟超过 `max_action_age_s` | 降低 `control_hz`、增大 `action_chunk_execute_steps`，或与 LiteArm 支持人员评估时效上限。 |
| 动作因变化量限制被拒绝 | 模型输出与当前姿态差异过大 | 让机械臂接近训练初始姿态，或与 LiteArm 支持人员评估 `max_arm_delta_rad`。未经安全评审不要提高限制。 |
| 模型返回 HTTP 401 或 403 | 模型 Token 缺失或过期 | 把当前 Token 写入 `/etc/litearm/client.env` 中 `inference.auth_token_env` 指定的变量，然后重启。 |

## 7. 服务与日志

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 服务启动后立即退出 | 配置无效或设备缺失 | `litearm logs` 显示启动错误。运行 `litearm doctor`。 |
| doctor 报告 `configuration decode` FAIL | 配置中有未知字段或无效组合 | 对照已安装版本的[配置参考](configuration.zh-CN.md)检查文件。安装夹爪时传入启动负载值，并保持机械臂和夹爪使能标志一致。 |
| 服务无法访问串口 | 另一个进程占用了 `/dev/ttyACM0` | 停止另一个客户端。串口只能由一个进程占用。 |
| 录制过程中磁盘写满 | 数据集目录位于小分区 | 把 `dataset.root` 指向更大的磁盘，或归档数据集。 |

## 8. 诊断包

上面的表格无法解决时：

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

把诊断包、客户端版本和故障发生的大致时间一起发送。诊断包会脱敏密码、Token 和云凭据。
