[English](data-collection.md) | 简体中文

本指南面向现场工程师，说明如何在 LiteArm 机器人主机上完成一次完整的同构遥操数据采集：准备硬件、启动上游遥操和客户端、执行平台会话、安全停止，并处理常见问题。安装和配置客户端请先阅读部署指南和配置参考。

# 数据采集使用指南

## 1. 准备硬件

需要准备：

- 一台主臂和一台从臂，均已上电并固定在台面上。
- 从臂安装 LiteGrip，并已测量负载质量和质心。
- 末端 `wrist` 相机和固定视角的 `front` 相机，两路都必须输出 640×480、30 fps。
- 两条独立 SocketCAN 总线，两个夹爪各用一条，速率 1 Mbit/s。
- 每次上电测试时，物理急停都在手边。
- 客户端已安装为 `litearm-robot-client` 服务。
- 使用视频时，操作员网络可入站访问 TCP 8443 和 8444。
- 从臂主机上的回环端口 17449 空闲。

本模式下，上游 `litearm-teleop-isomorphic` 进程是两条臂和两个夹爪的唯一写入者。客户端是只读的：它不打开从臂 CDC 串口或夹爪 CAN 总线，采集期间也不下发运动目标。客户端持有 `wrist`、`front` 两路相机、MQTT 会话、v2.1 数据集、视频编码和上传。

开始前检查设备：

```bash
sudo litearm doctor
ls -l /dev/video*
ip -br link show type can
```

`litearm doctor` 会检查串口、相机、CAN 接口、MQTT 连接和采集配置。继续之前先处理所有 `FAIL`。

从臂 CDC 路径和相机 selector 必须与部署记录一致。不要用 `/dev/ttyACM*` 编号判断哪台是主臂；编号会随插拔变化。

## 2. 配置采集模式

默认采集模式是同构遥操录制模式。`litearm setup` 会写入旧版拖拽模式的默认值，不会创建采集段。请安装准备好的配置：

- `collection_robot` 和 `collection_teleop` 成对设置，两段的 record source 字段完全一致。
- `dataset.action_source` 为 `current_action`。
- `robot.enable_on_startup` 为 `false`。
- 两路相机使用显式且互不相同的 selector，640×480、30 fps。
- `inference.allow_remote_motion` 为 `false`。

把准备好的文件安装到 `/etc/litearm/config.local.json`，权限 0600，属主 `litearm`。如果仍需要用向导写入 MQTT 值，先运行向导，再用准备好的文件覆盖结果。

**不要**在安装该配置后重新运行 `litearm setup`。向导会重写拖拽模式默认值，组合后的配置无法通过校验。

完整示例和 record source 字段表见[配置参考](configuration.zh-CN.md#完整采集配置示例)。

## 3. 启动上游遥操和客户端

1. 给两条臂上电，拉起两条 CAN 总线，并核对从臂 CDC 路径和两路相机 selector。
2. 以固定版本启动上游 master 和 follower GUI。`lerobot_robot_litearm` 和 `litearm-teleop-isomorphic` 的具体 commit 见[迁移指南](migration-0.4-to-0.5.zh-CN.md)。继续之前确认稳定跟随和从臂负载。
3. 在从臂主机上，从固定的 `lerobot_robot_litearm` 检出启动录制桥：

   ```bash
   cd /path/to/lerobot_robot_litearm
   TELEOP_PY=/opt/litearm-teleop/.venv/bin/python
   env -u PYTHONPATH -u LD_LIBRARY_PATH "$TELEOP_PY" \
     tools/teleop_record_bridge.py \
     --cdc /dev/serial/by-id/usb-LiteArm_FOLLOWER-if00 \
     --peer LEADER_HOST --jport 17447 --arm-id armA --record-port 17449
   ```

   两端使用部署记录中的 `arm_id` 和 Zenoh 端口。

4. 启动客户端服务并确认在线：

   ```bash
   sudo systemctl enable --now litearm-robot-client
   litearm status
   litearm logs -f
   ```

   日志会显示 MQTT 连接和机器人 ID。本模式下客户端不打开从臂 CDC，只订阅桥。

客户端不启动、使能或停止上游 GUI。该生命周期由操作员管理。

## 4. 执行平台采集会话

平台按以下状态推进采集器：

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

1. 连接。客户端初始化 v2.1 数据集，打开两路相机，连接桥，进入 `unconfirmed`。桥未运行或帧过期返回 400。
2. 确认。客户端重新校验最新桥帧，进入 `ready`。
3. 开始录制。客户端创建 episode buffer，进入 `recording`。
4. 操作主臂。客户端按 `dataset.fps` 写入一帧，包含从臂状态和主臂目标。
5. 停止录制。客户端保存 episode，回到 `ready`。
6. 断开。客户端保存活动 episode、清空视频编码队列、关闭相机和 source，回到 `idle`；不会停止上游遥操。
7. 会话回到 `idle` 后上传。

注意：

- 每个数据集使用新的 `taskDir`。不要在同一个数据集里混用 `current_action`、`previous_state` 和 `next_state`。
- 停止录制后先等待 `Encoded N video(s)` 日志，再断开、停止服务或上传。
- 桥断流或 fault 时，recorder 会丢弃进行中的 episode 并回到 `idle`。处理桥状态后断开并重新连接。
- 命令返回成功不代表硬件已释放。

### 数据位置

数据集写入 `dataset.root`，默认是 `/var/lib/litearm/datasets`：

```text
datasets/<taskDir>/
  meta/info.json
  meta/episodes.jsonl
  data/chunk-000/episode_000000.parquet
  videos/chunk-000/observation.images.wrist/episode_000000.mp4
  videos/chunk-000/observation.images.front/episode_000000.mp4
```

数据集是 LeRobot v2.1。`observation.state` 和 `action` 各为 8 个值（七个关节弧度值加夹爪毫米值），包含 `wrist`、`front` 两路图像，`action_source=current_action`，视频 codec 为 `h264`。关节 action 是主臂发布的请求，不是从臂接受的目标。

会话回到 `idle` 后上传整个 `taskDir`。上传器会先校验契约，并拒绝没有 episode 的空数据集。

### 视频预览

客户端为每路相机启动一个 HTTPS WebRTC 服务。默认平台映射为：

| 本地相机 | 平台窗格 | 端口 |
| --- | --- | --- |
| `wrist` | `left_wrist_camera` | 8443 |
| `front` | `head_camera` | 8444 |

- 在操作员网络上放行入站 TCP 8443、8444 和 WebRTC UDP 端口段。
- 加载视频流前，先在浏览器中信任机器人证书。
- 画面只在平台连接会话后才有；相机由 recorder 独占。

## 5. 停止客户端

1. 停止录制，等待 `Encoded N video(s)` 日志。
2. 断开平台会话。
3. 停止服务：

   ```bash
   sudo systemctl stop litearm-robot-client
   litearm status
   ```

**不要**对客户端使用 `kill -9`。强制停止可能丢失待编码视频和进行中的 episode；在直接模式下还可能导致受控保持失效。请使用 `litearm stop` 或 `systemctl stop`。

进程意外退出时，先远离机械臂，必要时按下物理急停，再检查 `litearm status` 和 `litearm logs`。通过上游流程排除故障后再重启会话。

## 6. 日常维护

采集模式下，机械臂的使能、复位和回零都在上游 GUI 中完成。客户端不持有机械臂。

直接部署中，执行任何 `litearm arm` 命令前先停止服务；服务持有串口：

```bash
sudo systemctl stop litearm-robot-client
sudo litearm arm state
sudo litearm arm reset
sudo litearm arm home
sudo litearm arm payload 0.6 0 0 0.03
sudo systemctl start litearm-robot-client
```

- `state` 只读。
- `reset` 清除急停和故障锁存。先释放物理急停并确认原因。
- `home` 回到零位，执行前需要支撑。
- `payload` 设置实测末端负载质量和法兰坐标系下的质心。

联系支持前先生成诊断包：

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

日志、升级、回滚和备份见[运维手册](operations.zh-CN.md)。

## 7. 常见问题

| 现象 | 处理 |
| --- | --- |
| `teleop.connect` 返回 400，日志提示 record stream 未就绪 | 启动上游遥操和桥，确认稳定跟随后重试。 |
| `teleop.connect` 约 10 秒后返回 400 | 桥锁存了中断。查看日志中的 reason，重启桥和上游遥操。 |
| 日志报告 upstream SHA 不匹配 | 以固定版本重启上游进程，并重启桥。 |
| 日志报告参考 commit 不匹配 | 把 `reference_root` 指向固定检出，然后重启服务。 |
| 录制中 episode 被丢弃 | 桥帧过期、从臂 fault、watchdog 或夹爪无效。处理桥状态，断开后重新连接。 |
| `teleop.upload` 返回 409 | 断开会话，等待 `idle` 后上传。 |
| 上传失败并提示 `Dataset validation failed` | 数据集没有 episode、缺少 `meta/info.json`，或帧数为零。完整录制一条 episode 后重试。 |
| 相机无法解析 | 检查 `/dev/video*`，关闭其他相机程序，并运行 `sudo litearm doctor`。 |
| 客户端每隔几秒重连 | 另一个客户端使用了相同的 MQTT Client ID。停止另一个客户端。 |

完整现象表和桥锁存原因见[故障排查](troubleshooting.zh-CN.md)。

## 8. 安全红线

- 每次上电测试时物理急停必须在手边。MQTT 停止和服务停止是软件行为，不能替代物理急停。
- 机械臂运动期间必须有人在场。每次会话前确认负载、姿态和工作区。
- 通过上游 GUI 使能、启动和停止机械臂。不要通过强杀上游进程来停止会话。
- 上游遥操和客户端必须使用同一份物理夹爪标定。
- 桥在监听时不要启动远程推理。采集和推理互斥。
- 不要把数据集中的 action 当作从臂实测运动；关节 action 是主臂发布的请求。

## 9. 每日检查清单

- [ ] 工作区清空、机械臂固定、急停可用。
- [ ] `sudo litearm doctor` 没有 `FAIL`。
- [ ] 两条 CAN 总线都以 1 Mbit/s 拉起。
- [ ] 从臂负载与安装的夹爪一致。
- [ ] 上游遥操跟随稳定。
- [ ] 桥在 `127.0.0.1:17449` 监听。
- [ ] 客户端在平台上显示在线。
- [ ] 首次会话能保存 episode 并完成两路视频编码。
- [ ] 停止服务或上传前已断开会话。

## 10. 相关文档

- [单臂拖拽采集](single-arm-collection.zh-CN.md)：旧版零重力拖拽模式。
- [部署指南](deployment.zh-CN.md)：安装客户端并启动服务。
- [配置参考](configuration.zh-CN.md)：所有字段和完整采集示例。
- [运维手册](operations.zh-CN.md)：日志、诊断、升级和备份。
- [故障排查](troubleshooting.zh-CN.md)：现象、原因和处理。
- [安全说明](safety.zh-CN.md)：物理安全和运动验收。
