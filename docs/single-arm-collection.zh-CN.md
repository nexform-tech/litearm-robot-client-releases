[English](single-arm-collection.md) | 简体中文

本指南面向现场工程师，说明 LiteArm 机器人主机上的旧版单臂拖拽采集模式：准备机械臂、配置拖拽模式、在平台上执行零重力录制、安全停止，并处理常见问题。适用于仍在使用单臂流程、尚未切换到默认同构遥操采集模式的现场。

# 单臂拖拽采集使用指南

## 1. 准备硬件

需要准备：

- 一台 LiteArm 机械臂，已上电并固定在台面上。
- 安装 LiteGrip 时使用夹爪；无夹爪机械臂暴露七个关节字段。
- 末端 `wrist` 相机，输出 640×480、30 fps。默认使用 `index_or_path: "auto"`。
- 安装 LiteGrip 时，准备一条 1 Mbit/s 的 SocketCAN 总线。
- 每次上电测试时，物理急停都在手边。
- 客户端已安装为 `litearm-robot-client` 服务。
- 使用视频时，操作员网络可入站访问 TCP 8443。

检查主机和设备：

```bash
sudo litearm doctor
ls -l /dev/video*
ip -br link show type can
```

机械臂通常是 `/dev/ttyACM0`。相机节点可能在 `/dev/video0` 和 `/dev/video2` 之间变化；`auto` 会在操作连接时重新识别，也接受 by-id 路径。

机械臂每次上电都会锁存急停。停止服务、清除锁存后再启动：

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm reset
sudo systemctl start litearm-robot-client
```

## 2. 配置拖拽模式

运行配置向导并按提示填写：

```bash
sudo litearm setup
```

向导会写入 `/etc/litearm/config.local.json`（权限 0600）和旧版拖拽模式的默认值：

- `teleop: {"type": "litearm_echo", "passive_recording": true}`，记录实测关节姿态，不发送电机目标。
- `dataset.action_source` 为 `previous_state`。
- `robot.zero_gravity_on_collection` 为 `true`。
- 配置一路 `wrist` 相机。

完成安全检查后，开启机械臂和夹爪门控：

```bash
sudo litearm setup --enable-motion
```

该命令还会把 `inference.allow_remote_motion` 设为 `true`。只做采集的现场需要在 `/etc/litearm/config.local.json` 中把它改回 `false` 并重启服务。安装夹爪时，先测量负载，再传入数值或回答提示。

向导会同时开启启动保持和连接使能。`robot.enable_on_startup=true` 时，服务启动后、平台连接前机械臂就会使能。保持工作区清空，物理急停可达。如果只想在平台连接时使能，把 `robot.enable_on_startup` 设为 `false`，保留 `robot.enable_on_connect=true`。

不要在拖拽模式配置中加入 `collection_robot` 或 `collection_teleop`；这两段用于选择同构遥操录制模式。

## 3. 启动客户端

```bash
sudo systemctl enable --now litearm-robot-client
litearm status
litearm logs -f
```

预期结果：`status` 显示 `active (running)`，日志显示 MQTT 连接和机器人 ID。

如果开启了启动保持，机械臂会在此时使能。继续之前确认姿态和工作区。平台连接步骤会使能夹爪并进入零重力。

## 4. 执行平台采集会话

平台按以下状态推进采集器：

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

1. 连接。客户端打开串口和相机（安装夹爪时还有夹爪 CAN 总线），使能机械臂和夹爪，进入零重力。机械臂变为可手推状态；先扶住或确认它处于安全姿态。
2. 确认。客户端重新校验设备状态，进入 `ready`。
3. 开始录制。客户端进入 `recording`，按 `dataset.fps` 写帧。
4. 手拖机械臂完成任务。实测关节姿态作为 observation；数据集使用 `previous_state` action 规则。
5. 停止录制。客户端保存 episode，回到 `ready`。零重力保持有效，可以继续下一条。
6. 断开。客户端退出零重力并在当前姿态执行受控保持。本模式没有上游进程需要停止。
7. 会话回到 `idle` 后上传。

注意：

- 手拖期间夹爪保持当前位置。echo 遥操作不产生夹爪动作；需要开合夹爪的任务必须另有动作来源。
- 按下急停或保活中断会锁存 `EMERGENCY`。排除原因并复位机械臂后再重新连接。
- 拖动姿态超出软限位时，受控保持会被跳过，机械臂可能缓慢下坠。断开前先把机械臂拖回正常范围。
- 停止录制后先等待 `Encoded N video(s)` 日志，再断开、停止服务或上传。
- 命令返回成功不代表硬件已释放。

### 数据位置

数据集写入 `dataset.root`，默认是 `/var/lib/litearm/datasets`：

```text
datasets/<taskDir>/
  meta/info.json
  meta/episodes.jsonl
  data/chunk-000/episode_000000.parquet
  videos/chunk-000/observation.images.wrist/episode_000000.mp4
```

数据集是 LeRobot v2.1。`observation.state` 和 `action` 各为 8 个值（七个关节弧度值加夹爪毫米值；无夹爪时为 7 个值），包含一路 `wrist` 图像，`action_source=previous_state`，视频 codec 为 `h264`。

会话回到 `idle` 后上传整个 `taskDir`。上传器会先校验契约，并拒绝没有 episode 的空数据集。切换 action 规则时必须使用新的 `taskDir`；不要把 `previous_state` 和 `current_action` 记录混在同一数据集。

### 视频预览

客户端为 `wrist` 相机启动一个 HTTPS WebRTC 服务，并以 `left_wrist_camera` 上报，端口 8443：

- 在操作员网络上放行入站 TCP 8443 和 WebRTC UDP 端口段。
- 加载视频流前，先在浏览器中信任机器人证书。
- 平台可能显示 `head_camera` 和 `right_wrist_camera` 窗格，但本模式只有一路相机，这些窗格没有画面。

## 5. 停止客户端

1. 停止录制，等待 `Encoded N video(s)` 日志。
2. 断开平台会话。确认零重力已退出且机械臂保持当前姿态。
3. 停止服务：

   ```bash
   sudo systemctl stop litearm-robot-client
   litearm status
   ```

**不要**对客户端使用 `kill -9`。客户端用 0.04 秒保活维持零重力。强制终止会停止保活，固件在 0.1 秒内进入低刚度状态，伸展的机械臂可能下坠。请使用 `litearm stop` 或 `systemctl stop`。

进程意外退出时，先扶住机械臂或按下物理急停，检查 `litearm status` 和 `litearm logs`，复位并使能机械臂后再重启会话。

## 6. 日常维护

执行任何机械臂命令前先停止服务；服务持有串口：

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm state
sudo litearm arm reset
sudo litearm arm home
sudo litearm arm payload 0.6 0 0 0.03
sudo systemctl start litearm-robot-client
```

- `state` 只读，输出使能状态、模式、关节角和负载。
- `reset` 清除急停和故障锁存。先释放物理急停并确认原因。
- `home` 回到零位，执行前需要支撑。
- `payload` 设置实测末端负载质量和法兰坐标系下的质心，单位米。数值只写 RAM，重新上电会丢失，上电后需要重新写入。

联系支持前先生成诊断包：

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

日志、升级、回滚和备份见[运维手册](operations.zh-CN.md)。

## 7. 常见问题

| 现象 | 处理 |
| --- | --- |
| 客户端提示 `config.local.json` 权限不是 0600 | 执行 `sudo chmod 600 /etc/litearm/config.local.json`。 |
| 连接时报串口被占用 | 停止另一个客户端或 `litearm arm` 命令。串口只能被一个进程占用。 |
| 使能被拒绝并报 `ERR{0x10,0x06}` | 机械臂仍处于上电 `EMERGENCY` 锁存。停止服务，执行 `sudo litearm arm reset`，再重新连接。 |
| 连接后机械臂不动或发软 | 零重力已生效，属于正常现象。用手拖动机械臂，并检查日志中的 `zero-gravity drag-teach active`。 |
| 断开后机械臂缓慢下坠 | 拖动姿态超出软限位，受控保持被跳过。断开前拖回正常范围，或停止服务后执行 `sudo litearm arm home`。 |
| 相机无法解析 | 检查 `/dev/video*`，关闭其他相机程序，并运行 `sudo litearm doctor`。 |
| 视频窗格黑屏 | 放行入站 TCP 8443，信任机器人证书，并确认浏览器能访问机器人主机。 |
| 客户端每隔几秒重连 | 另一个客户端使用了相同的 MQTT Client ID。停止另一个客户端。 |
| 平台看得到 episode 但打不开 | 记录数据集名称和报错并联系 LiteArm 支持；本地可用 `meta/info.json` 和 Parquet 文件核对。 |

完整现象表见[故障排查](troubleshooting.zh-CN.md)。

## 8. 安全红线

- 每次上电测试时物理急停必须在手边。MQTT 停止和服务停止是软件行为，不能替代物理急停。
- 机械臂运动期间必须有人在场。每次会话前确认负载、姿态和工作区。
- 零重力期间不要使用 `kill -9`。保活停止后机械臂可能下坠。
- 服务连接期间不要运行 `litearm arm` 命令；串口是独占的。
- 没有支持人员指导时，不要失能机械臂或把负载参数写入 Flash。带负载的机械臂在失能后会下坠。
- 为安装的夹爪实测负载，不要从另一台机械臂复制数值。
- 没有完成远程推理验收前，不要修改 `inference.allow_remote_motion`。

## 9. 每日检查清单

- [ ] 工作区清空、机械臂固定、急停可用。
- [ ] `sudo litearm doctor` 没有 `FAIL`。
- [ ] 安装夹爪时 CAN 总线以 1 Mbit/s 拉起。
- [ ] 上电或急停后已复位机械臂。
- [ ] 负载与安装的夹爪一致。
- [ ] 客户端在平台上显示在线。
- [ ] 首次会话能保存 episode 并完成视频编码。
- [ ] 停止服务或上传前已断开会话。
- [ ] `litearm logs` 中没有控制循环错误或 action timeout。

## 10. 相关文档

- [数据采集使用指南](data-collection.zh-CN.md)：默认的同构遥操采集模式。
- [部署指南](deployment.zh-CN.md)：安装客户端并启动服务。
- [配置参考](configuration.zh-CN.md)：所有字段，包括拖拽模式默认值。
- [运维手册](operations.zh-CN.md)：日志、诊断、升级和备份。
- [故障排查](troubleshooting.zh-CN.md)：现象、原因和处理。
- [安全说明](safety.zh-CN.md)：物理安全和运动验收。
