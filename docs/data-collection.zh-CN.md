[English](data-collection.md) | 简体中文

本文说明 LiteArm Robot Client 如何通过 LiteArm 平台命令录制上游同构遥操过程的数据，面向准备遥操主机并执行采集会话的现场工程师。

# 数据采集

## 1. 模式说明

默认采集模式录制上游 `litearm-teleop-isomorphic` 进程。

- 上游进程持有主臂、从臂、两条夹爪 CAN 总线、对齐、行程限位和伺服环，是两条臂和两个夹爪的唯一写入者。
- 客户端是只读的。采集期间它不打开从臂 CDC 串口或夹爪 CAN 总线，也不下发运动目标。
- 客户端持有 `wrist`、`front` 两路相机、MQTT 会话、v2.1 数据集、后台视频编码和上传。

```text
主臂主机                           从臂主机
┌──────────────────────┐           ┌──────────────────────────────────────┐
│ liteteleop master    │  zenoh    │ liteteleop follower GUI              │
│ 主臂零重力            │─17447────►│ 从臂跟随 + 夹爪 CAN                  │
└──────────────────────┘           │ + tools/teleop_record_bridge.py      │
                                   │   在 127.0.0.1:17449 发布 JSON       │
                                   └───────────────┬──────────────────────┘
                                                   │ record_status / record_info
                                                   ▼
                                   ┌──────────────────────────────────────┐
                                   │ litearm-robot-client                 │
                                   │ MQTT + 相机 + v2.1 数据集            │
                                   │ + 上传 + 视频                        │
                                   └──────────────────────────────────────┘
```

桥发布的一组配对帧中，主臂目标是“从臂反馈到达时已经收到的最新目标”。两个时间戳都是从臂主机上的本机单调接收时间，因此 source 要求 `assume_same_clock=true`。

旧版单臂拖拽模式（`litearm_echo` 加 `teleop.passive_recording=true`）仍然可用，但不是默认模式，见[配置参考](configuration.zh-CN.md#7-采集与视频字段)。

### 固定版本

| 组件 | 版本 |
| --- | --- |
| `lerobot_robot_litearm` 参考检出 | commit `316355cc17ad9a7dc6084a6ce4fff18989d26866` |
| `litearm-teleop-isomorphic` | commit `975e337f30ee6a390079f1e88e8c0c26d72c0405` |
| 客户端 LeRobot | `0.3.3` |

客户端在加载录制层之前校验参考检出 commit，在接收流之前校验 `record_info.upstream_sha` 是否等于遥操 commit。版本不一致时 `teleop.connect` 会明确失败，避免混用不同桥语义。

固定的参考检出和上游遥操环境属于遥操部署，不在客户端安装包内。如果主机上没有该检出，请联系 LiteArm 支持人员获取对应版本。

## 2. 准备硬件

需要：

- 一台主臂和一台从臂，均已上电并固定在台面上。
- 从臂安装 LiteGrip，并已测量负载质量和质心。
- 末端 `wrist` 相机和固定视角的 `front` 相机，两路都必须输出 640×480、30 fps。
- 两条独立 SocketCAN 总线，两个夹爪各用一条，速率 1 Mbit/s。
- 每次上电测试时，物理急停都在手边。
- 客户端已安装到 `/opt/litearm-robot-client`，并已注册 `litearm-robot-client` 服务。
- 使用视频时，操作员网络可入站访问 TCP 8443 和 8444。
- 从臂主机上的回环端口 17449 空闲。

启动遥操前核对设备：

```bash
for d in /dev/ttyACM*; do
  printf "%s -> " "$d"
  udevadm info -q property -n "$d" | grep '^ID_SERIAL='
done

ls -l /dev/v4l/by-id/
ip -br link show type can
```

CDC 序列号和相机 selector 必须与部署记录中的角色一致。`/dev/ttyACM*` 编号会随插拔变化，不能用它判断哪台是主臂。

## 3. 配置客户端

`litearm setup` 会写入单相机拖拽模式的默认值（`teleop=litearm_echo`、`dataset.action_source=previous_state`），不会创建同构遥操录制模式。请手工添加 `collection_robot` 和 `collection_teleop` 两段，删除 `teleop` 段或设为 `null`，然后在启动服务前运行 `litearm doctor`。

**不要**在遥操录制配置上重新运行 `litearm setup`。向导会重写拖拽模式默认值，组合后的配置无法通过校验。

下面的示例是一份完整配置。请把设备路径、主机名和凭据替换为实际部署值：

```json
{
  "robot": {
    "type": "litearm_grip_camera",
    "id": "armA",
    "port": "/dev/serial/by-id/usb-LiteArm_FOLLOWER-if00",
    "enable_on_startup": false,
    "enable_on_connect": false,
    "zero_gravity_on_collection": false,
    "gripper_present": true,
    "gripper_channel": "can0",
    "gripper_can_id": 8,
    "gripper_calibration_path": "/var/lib/litearm/calibration/litegrip.json",
    "cameras": {
      "wrist": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-WRIST_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      },
      "front": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-FRONT_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      }
    }
  },
  "collection_robot": {
    "type": "litearm_teleop_mirror",
    "id": "armA-teleop-record",
    "reference_root": "/opt/litearm/reference/lerobot_robot_litearm",
    "reference_commit": "316355cc17ad9a7dc6084a6ce4fff18989d26866",
    "record_host": "127.0.0.1",
    "record_port": 17449,
    "arm_id": "armA",
    "session_id": "litearm-teleop-record",
    "record_protocol": "gui_bridge",
    "require_gripper": true,
    "assume_same_clock": true,
    "gripper_channel": "can0",
    "gripper_can_id": 8,
    "gripper_calibration_path": "/var/lib/litearm/calibration/litegrip.json",
    "cameras": {
      "wrist": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-WRIST_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      },
      "front": {
        "type": "opencv",
        "index_or_path": "/dev/v4l/by-id/usb-FRONT_CAMERA-video-index0",
        "width": 640,
        "height": 480,
        "fps": 30
      }
    }
  },
  "collection_teleop": {
    "type": "litearm_teleop_action",
    "id": "armA-teleop-action",
    "reference_root": "/opt/litearm/reference/lerobot_robot_litearm",
    "reference_commit": "316355cc17ad9a7dc6084a6ce4fff18989d26866",
    "record_host": "127.0.0.1",
    "record_port": 17449,
    "arm_id": "armA",
    "session_id": "litearm-teleop-record",
    "record_protocol": "gui_bridge",
    "require_gripper": true,
    "assume_same_clock": true
  },
  "dataset": {
    "action_source": "current_action",
    "root": "/var/lib/litearm/datasets",
    "fps": 30,
    "video": true,
    "vcodec": "h264",
    "push_to_hub": false
  },
  "video_streams": {
    "left_wrist_camera": "https://robot-host:8443",
    "head_camera": "https://robot-host:8444"
  },
  "inference": {
    "allow_remote_motion": false,
    "model_protocol": "auto"
  },
  "mqtt": {
    "broker_host": "mqtt.example.com",
    "broker_port": 1883,
    "robot_id": "armA",
    "username": "device-username",
    "password": "******"
  }
}
```

配置必须同时满足：

- `collection_robot` 和 `collection_teleop` 成对设置。
- 两段的 record source 字段完全一致。参考层会拒绝不一致，避免把一条流的观测配到另一条流的 action。
- `dataset.action_source` 为 `current_action`。使用 `previous_state` 创建过的数据集必须换一个 `taskDir`。
- `robot.enable_on_startup` 为 `false`；运行时从臂由上游遥操占用。
- 两路相机使用显式且互不相同的 selector。`auto` 无法在两路相机之间选择。
- 8 维契约下 `require_gripper` 为 `true`，并且只配置一个夹爪标定来源。

### Record source 字段

| 字段 | 默认值 | 含义 |
| --- | --- | --- |
| `reference_root` | 必填 | 固定的 `lerobot_robot_litearm` 检出。 |
| `reference_commit` | `316355c...` | 导入前校验的完整 commit。 |
| `record_host`、`record_port` | `127.0.0.1`、`17449` | 桥监听地址。 |
| `arm_id` | `armA` | 桥 topic 段，必须与上游两端一致。 |
| `session_id` | `litearm-teleop-record` | 共享 source 的注册键。 |
| `topic_prefix` | `litearm/record_bridge/v1` | JSON 协议固定值。 |
| `record_protocol` | `gui_bridge` | 固定遥操版本决定。 |
| `require_gripper` | `true` | 8 维契约。 |
| `max_*_age_ms` | `100` | 本机接收时间年龄上限。 |
| `stale_s` | `0.3` | 整帧年龄上限。 |
| `first_frame_timeout_s` | `10` | `teleop.connect` 等待就绪上限。 |

mirror 还需要夹爪通道、CAN ID 和标定。它通过 `litegrip` 加载标定，不会打开 CAN 总线。生产环境应使用实测的 `gripper_calibration_path`；`gripper_mount=normal` 只是开发用的标称模板。上游 GUI 和客户端必须使用同一份物理标定，否则毫米列的尺度会错。

## 4. 启动上游遥操和桥

1. 给两条臂上电，拉起两条 CAN 总线，并按序列号核对两路相机 selector 和从臂 CDC 路径。
2. 在主臂主机上以固定版本启动 master：

   ```bash
   python -m liteteleop --role master
   ```

3. 在从臂主机上，从固定的 `lerobot_robot_litearm` 检出启动 follower GUI 和录制桥：

   ```bash
   LEADER_HOST=leader-host.example
   TELEOP_PY=/path/to/teleop-venv/bin/python
   env -u PYTHONPATH -u LD_LIBRARY_PATH "$TELEOP_PY" \
     tools/teleop_record_bridge.py \
     --cdc /dev/serial/by-id/usb-LiteArm_FOLLOWER-if00 \
     --peer "$LEADER_HOST" --jport 17447 --arm-id armA --record-port 17449
   ```

   两端使用相同的 `arm_id` 和 Zenoh 端口。桥工具会拒绝非 `975e337` 的遥操版本。

4. 在上游 GUI 中连接、设置负载、使能、启动遥操，并确认稳定跟随。桥开始发布 `record_info` 和配对状态帧。

客户端不启动、使能或停止上游 GUI。该生命周期由操作员管理，以保留上游安全流程。

## 5. 检查并启动客户端

启动服务前运行 doctor：

```bash
sudo litearm doctor
```

本模式下 doctor 还会检查：

- 参考检出存在，且 commit 与 `reference_commit` 一致；
- `127.0.0.1:17449` 正在监听；
- 两路相机 selector 都能解析；
- 夹爪标定文件可读。

然后启动服务：

```bash
sudo systemctl start litearm-robot-client
litearm logs -f
```

预期结果是日志显示 MQTT 连接和机器人 ID。本模式下客户端不会打开从臂 CDC，只订阅桥。

## 6. 执行平台采集会话

平台按以下状态推进采集器：

```text
idle → unconfirmed → ready → recording → ready → ... → idle
```

| 平台命令 | 本模式行为 |
| --- | --- |
| `teleop.connect` | 初始化 v2.1 数据集，连接相机和共享 record source，等待有效桥帧，进入 `unconfirmed`。桥未运行或帧过期返回 400；客户端不打开 CDC 或 CAN。 |
| `teleop.confirm_connection` | 重新校验最新帧，进入 `ready`。 |
| `teleop.start_recording` | 再次校验，创建 episode buffer，进入 `recording`。 |
| 控制循环 | 从同一桥帧读取从臂状态和主臂目标，把夹爪换算为毫米，并按 `dataset.fps` 写帧。 |
| `teleop.stop_recording` | 保存 episode，回到 `ready`。 |
| `teleop.disconnect` | 保存活动 episode、清空视频编码队列、关闭相机和 source，回到 `idle`；不会停止上游遥操。 |
| `teleop.upload` | 采集会话仍存在时返回 409。断开后再上传。 |
| `status.teleop` | 返回 recorder 状态；`res.error` 带最近一次 abort 原因。 |
| `status.video_streams` | 为每路采集相机上报一个窗格。 |

注意：

- 每个数据集使用新的 `taskDir`。不要把 `current_action` 录制与旧的 `previous_state` 拖拽数据集混用。
- 平台 `itemId` 只用于跟踪，永远不是 LeRobot 的零基 `episode_index`。
- 桥断流、帧过期、关节 fault、watchdog 或夹爪不可用时，recorder 会中止会话：丢弃进行中的 episode，置为 `idle`，并保留会话供 `teleop.disconnect` 清理。不会保存半截训练样本。
- 命令返回成功不代表硬件已释放。会话失败时检查 `litearm logs`。

## 7. 数据契约

| 数据集字段 | 来源 | 单位 |
| --- | --- | --- |
| `observation.state` | 从臂实测 `q_meas` | rad |
| `action`（关节） | 主臂发布 `q_leader` | rad |
| `action`（夹爪） | 从爪连续目标 `grip_target_rad` | 经标定换算为 mm |
| `observation.images.wrist` | 本机 `wrist` 相机 | 640×480×3 |
| `observation.images.front` | 本机 `front` 相机 | 640×480×3 |
| `gripper.pos` 观测 | 从爪实测 `grip_meas_rad` | 经标定换算为 mm |
| `dataset.action_source` | `current_action` | `meta/info.json` |
| `robot_type` | `litearm_grip_camera` | `meta/info.json` |
| `codebase_version` | `v2.1` | `meta/info.json` |
| 视频 codec | `h264` | `meta/info.json` 和 MP4 流 |
| `meta/stats.json` | 创建时和每个 episode 保存后写入 | 数据集元数据 |

关节 action 是 `leader.q_published`：主臂在从臂应用限位之前的请求，不是从臂接受的目标。夹爪 action 是从爪连续目标。这种混合来源是桥的既定契约。

平台上传路径会拒绝非 v2.1、缺少 float32 `observation.state`/`action`、缺少视频特征、使用非 h264 codec、缺少元数据 JSONL 或 `robot_type` 为空的数据集。校验在创建压缩包之前执行。

`require_gripper=false` 可以录制 7 维，但本模式的首版验收口径是 8 维加 `wrist`、`front` 两路图像。

## 8. 视频流

客户端为每路采集相机启动一个 HTTPS WebRTC 服务。默认平台窗格映射为：

| 本地相机 | 平台窗格 | 端口 |
| --- | --- | --- |
| `wrist` | `left_wrist_camera` | 8443 |
| `front` | `head_camera` | 8444 |

- 平台向每个地址的 `<url>/offer` 发起 SDP 协商。
- 旧的单条 `left_wrist_camera` 配置提供主机和起始端口，客户端把下一个端口分配给剩余相机。
- 平台使用不同窗格名时，用 `video_stream.camera_slots` 覆盖，例如 `{"front": "right_wrist_camera"}`。
- 在操作员网络上放行入站 TCP 8443、8444 和 WebRTC UDP 端口段。
- 画面只在平台会话连接后才有；相机由采集器独占，视频服务不会提前打开。

## 9. 停止、断开和上传

`teleop.stop_recording` 同步写入 episode 的 Parquet、统计和元数据，然后把相机视频编码放入有界后台队列并返回。下一条 episode 可以立即开始。

- 日志先出现 `Saved episode ...`，稍后出现 `Encoded N video(s) for episode ...`。
- 后台 worker 优先使用 ffmpeg，失败时回退到 PyAV 编码器。检查是否有 `ffmpeg encoding failed ... using the PyAV encoder`；常见原因是视频目录不存在或不可写、ffmpeg 缺失、磁盘满。
- `teleop.disconnect` 会在关闭数据集前清空队列，因此最终断开或上传可能等待未完成的编码。
- 队列满（4 条待编码）时，该 episode 回退为同步编码，停止响应会再次变慢。

平台超时窗口很短时，**不要**在停止 episode 后立即上传或断开，先等待 `Encoded` 日志。如果平台已经超时，episode 可能仍在本地；发送 `teleop.disconnect`，检查 `meta/info.json` 和视频，再重新连接或上传。

会话回到 `idle` 后，上传整个 `dataset.root/taskDir` 目录。上传器在压缩前校验 v2.1 契约，并打包整个目录；`itemIds` 不会裁剪压缩包。

## 10. 故障处理

### 桥锁存错误

参考桥在发布过一组有效配对后，会保留第一次中断原因。客户端会看到 `valid=false` 和具体 reason；`teleop.connect` 会等待 `first_frame_timeout_s`（默认 10 秒）后返回 400。

| 桥 reason | 操作 |
| --- | --- |
| `teleop_stopped` | 停止上游从臂 GUI，重启桥和上游遥操，重新启动遥操并确认稳定跟随。不要在已锁存的桥上只点一次“启动遥操”。 |
| `follower_disconnect_requested` | 重新连接并使能从臂后重启桥。 |
| `emergency_stop_requested` | 解除急停，按上游流程复位机械臂，然后重启桥。 |
| `arm_settings_changed` | 按上游流程退出 GUI，按新的角色、地址、端口或 `arm_id` 重启桥。 |

桥重新发布有效 `record_info` 和 `record_status` 配对后，平台可以重试 `teleop.connect`。

### 与推理共存

直接 `robot` 段仍是远程推理使用的设备。桥端口在监听时，客户端拒绝 `inference.prepare` 并返回 400，避免直接臂与上游遥操争抢 CDC 或 CAN。先停止上游遥操；随后 operation coordinator 会阻止并发采集。

## 11. 安全与限制

- 物理急停始终必需。MQTT 停止路径和客户端 `stop_motion` 是软件行为，不能替代急停。
- 上电测试时操作员必须在场，并在每次会话前确认负载、姿态和工作区。
- 客户端不管理上游 GUI 生命周期，也不能证明命令返回时机械臂已经释放。
- 关节 action 是主臂发布的请求，不是从臂接受的目标。不要把数据集中的 action 当作从臂实测运动。
- 无硬件测试不能证明相机、CAN、USB、时序或安全运动。必须在目标机器人上完成验收。

## 12. 相关文档

- [配置参考](configuration.zh-CN.md)：所有客户可见字段。
- [部署指南](deployment.zh-CN.md)：安装客户端并启动服务。
- [运维手册](operations.zh-CN.md)：日志、诊断、升级和备份。
- [故障排查](troubleshooting.zh-CN.md)：现象、原因和处理。
- [安全说明](safety.zh-CN.md)：物理安全和运动验收。
