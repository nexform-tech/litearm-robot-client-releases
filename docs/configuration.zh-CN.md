[English](configuration.md) | 简体中文

本参考列出 `/etc/litearm/config.local.json` 中客户可见的字段，并说明密钥的存放方式。配置向导写入基础的单相机配置；使用默认的同构遥操录制模式或向导未覆盖的场景时，请手工编辑该文件。

# 配置参考

## 1. 文件位置

| 文件 | 用途 | 权限 |
| --- | --- | --- |
| `/etc/litearm/config.local.json` | 客户端配置。 | 0600，属主 `litearm` |
| `/etc/litearm/client.env` | 可选的服务环境变量密钥。 | 0600，属主 `litearm` |

`client.env` 存在时，服务会加载它。模型 Token 放在这里，不要写进 JSON。

修改配置后重启服务：

```bash
sudo systemctl restart litearm-robot-client
```

## 2. 最小配置

无夹爪、单个腕部相机、使用旧版拖拽模式并启用远程推理的配置。默认的同构遥操录制模式见[数据采集指南](data-collection.zh-CN.md)。

```json
{
  "robot": {
    "type": "litearm_grip_camera",
    "id": "80B21061",
    "port": null,
    "gripper_present": false,
    "calibration_dir": "/var/lib/litearm/calibration",
    "enable_on_startup": true,
    "cameras": {
      "wrist": {
        "type": "opencv",
        "index_or_path": "auto",
        "width": 640,
        "height": 480,
        "fps": 30
      }
    }
  },
  "dataset": {
    "root": "/var/lib/litearm/datasets",
    "fps": 30,
    "video": true,
    "action_source": "previous_state"
  },
  "mqtt": {
    "broker_host": "mqtt.example.com",
    "broker_port": 1883,
    "robot_id": "80B21061",
    "username": "device-username",
    "password": "******"
  },
  "inference": {
    "allow_remote_motion": true,
    "task_instruction": "pick and place",
    "model_protocol": "auto",
    "model_family": "auto",
    "model_url_override": "",
    "gr00t_predict_path": "/act_multi_steps",
    "action_chunk_execute_steps": 8,
    "auth_token_env": "LITEARM_MODEL_API_KEY"
  },
  "teleop": {
    "type": "litearm_echo",
    "passive_recording": true
  },
  "video_streams": {
    "left_wrist_camera": "https://robot-host:8443"
  }
}
```

`litearm setup` 会写入真实密码。不要把密码复制到工单、聊天或文档中。

配置向导默认关闭运动门控。完成安全检查后执行 `sudo litearm setup --enable-motion` 开启启动保持和远程运动。上面的示例展示的是开启后的状态。

## 3. 机器人字段

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `robot.type` | `litearm_grip_camera` | 机器人插件名。保持该值。 |
| `robot.id` | 无 | 平台注册的设备 ID。 |
| `robot.port` | `null` | 串口。`null` 自动选择 STM32 CDC 设备。 |
| `robot.gripper_present` | `true` | `false` 暴露 `joint1.pos` 到 `joint7.pos`，并禁用 LiteGrip 操作。 |
| `robot.calibration_dir` | `/var/lib/litearm/calibration` | 每台设备独立的标定文件。 |
| `robot.enable_on_startup` | `false` | MQTT 启动前使能机械臂并保持当前姿态。配置向导在运行 `litearm setup --enable-motion` 之前保持 false。配置 `collection_robot` 时必须为 `false`；运行时机械臂由上游遥操持有。 |
| `robot.enable_on_connect` | `false` | 操作连接时使能机械臂。配置向导在 `--enable-motion` 之前保持 false。 |
| `robot.gripper_enable_on_connect` | `false` | 操作连接时使能 LiteGrip。`gripper_present=true` 时必须与 `robot.enable_on_connect` 相同。 |
| `robot.startup_payload_mass_kg` | `null` | 实测末端负载质量，单位 kg。安装夹爪且启动使能时必填。 |
| `robot.startup_payload_com_m` | `null` | 法兰坐标系下的实测负载质心，`[x, y, z]`，单位 m。 |
| `robot.disable_on_disconnect` | `false` | 操作断开后保持机械臂使能。 |
| `robot.zero_gravity_on_collection` | `false` | 采集期间进入拖拽示教模式。配置向导会写入 `true`；遥操录制模式下保持 `false`。 |
| `robot.cameras` | 必填 | 一路名为 `wrist` 的相机，或恰好 `wrist` 和 `front` 两路。双相机机器人必须为每路配置显式 selector；`auto` 和 `camera_match` 只适用于单相机。 |
| `robot.cameras.wrist.index_or_path` | `auto` | `auto` 按 USB 身份解析；也接受 by-id 路径。 |
| `robot.cameras.wrist.width` | `640` | 采集宽度。 |
| `robot.cameras.wrist.height` | `480` | 采集高度。 |
| `robot.cameras.wrist.fps` | `30` | 采集帧率。 |
| `robot.cameras.front.index_or_path` | 无 | 双相机机器人的第二路相机。配置 `front` 时必填；使用显式且不同的 selector。 |
| `robot.cameras.front.width` | `640` | 采集宽度。 |
| `robot.cameras.front.height` | `480` | 采集高度。 |
| `robot.cameras.front.fps` | `30` | 采集帧率。 |
| `robot.gripper_channel` | `can0` | LiteGrip 使用的 SocketCAN 接口。`gripper_present=false` 时忽略。 |
| `robot.gripper_can_id` | `8` | LiteGrip CAN ID。 |
| `robot.gripper_calibration_path` | `null` | 实测 LiteGrip 标定文件。安装夹爪时，该字段与 `robot.gripper_mount` 必须且只能配置一个。 |
| `robot.gripper_mount` | `null` | `normal` 或 `reverse` 标称模板。仅作开发快捷方式；生产环境使用实测标定。 |

遥操录制模式下，两路相机都必须使用 640×480、30 fps。
安装夹爪时，必须提供实测的负载质量和质心。运动使能时配置向导会询问这些值；只有操作员能测量。客户端在机械臂未使能时写入启动负载值，并在使能前回读校验。维护时可使用 `sudo litearm arm payload <kg> <x> <y> <z>` 写入相同数值。

`robot.calibration_dir`、`dataset.root` 和 `inference.inference_log_path` 必须使用绝对路径。`litearm setup` 会写入 `/var/lib/litearm` 下的路径；手工编辑时使用相对路径会按服务目录解析，并可能在升级时被替换。

`litearm doctor` 使用与服务启动相同的 schema 解码整个文件。未知字段、错误类型或无效组合（例如机械臂与夹爪使能标志不一致）都会报告为 `configuration decode` 失败。

## 4. 数据字段

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `dataset.root` | `/var/lib/litearm/datasets` | 数据集根目录。放在有足够空间的磁盘上。 |
| `dataset.fps` | `30` | 录制帧率。 |
| `dataset.video` | `true` | 编码视频。 |
| `dataset.vcodec` | `h264` | 视频 codec。平台上传路径会拒绝视频特征不是 `h264` 的数据集。 |
| `dataset.action_source` | `current_action` | `current_action` 记录同一帧的 action。`previous_state` 记录上一帧已保存的状态；配置向导为旧版拖拽模式写入该值。同一数据集不能混用两种规则；切换规则时必须使用新的 `taskDir`。 |
| `dataset.push_to_hub` | `false` | 上传到 Hugging Face Hub。平台上传场景保持 false。 |

## 5. MQTT 字段

| 字段 | 说明 |
| --- | --- |
| `mqtt.broker_host` | 设备注册页提供的 Broker 主机。 |
| `mqtt.broker_port` | Broker 端口。当前版本使用 1883。 |
| `mqtt.robot_id` | 必须等于 `robot.id`。 |
| `mqtt.client_id` | 可选，默认 `GID_robot@@@<robot_id>`。 |
| `mqtt.username` | 平台提供的设备凭据。 |
| `mqtt.password` | 平台提供的设备密钥。 |

## 6. 推理字段

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `inference.allow_remote_motion` | `false` | 本机运动许可。只有为 true 且会话已启动时才会下发远程动作。 |
| `inference.task_instruction` | 空 | 发送给策略的任务文本。填写训练时使用的文本。 |
| `inference.model_protocol` | `auto` | `auto`、`http_json`、`pi05_http`、`openpi_websocket`、旧版 `gr00t_http` 或 `disabled`。`auto` 在模型名包含 `gr00t` 时选择 `gr00t_http`，URL 为 `ws://` 或 `wss://` 时选择 `openpi_websocket`，其余情况选择 `http_json`。HTTP MessagePack 服务需要显式设置 `pi05_http`。 |
| `inference.model_family` | `auto` | `auto`、`gr00t`、`pi0` 或 `generic`。 |
| `inference.model_url_override` | 空 | 本地覆盖推理服务 URL。留空时使用操作下发的 URL。 |
| `inference.gr00t_predict_path` | `/act_multi_steps` | 旧版 GR00T 动作块端点。 |
| `inference.pi05_predict_path` | `/act_multi_steps` | HTTP MessagePack 动作端点，相对于服务路由前缀。 |
| `inference.action_chunk_execute_steps` | `8` | 执行 8 步后请求下一个 16 步动作块，让剩余缓冲覆盖 30 Hz 下的模型延迟。 |
| `inference.request_timeout_s` | `10.0` | 单次请求超时。 |
| `inference.max_action_age_s` | `0.5` | 动作块最大时效。 |
| `inference.max_arm_delta_rad` | `0.15` | 单步机械臂最大变化量。 |
| `inference.max_gripper_delta_mm` | `5.0` | 单步夹爪最大变化量，单位 mm。 |
| `inference.auth_token_env` | `LITEARM_MODEL_API_KEY` | 保存模型 Token 的环境变量名。 |

HTTP MessagePack 传输发送 `observation.images.front`、`observation.images.wrist`、8 维 `observation.state`（七个关节弧度值加夹爪毫米值）和任务文本。两路图像都是必需的，因此机器人需要配置 `wrist` 和 `front` 两路相机。它的 prepare 只检查 TCP 连通性，不请求 `/health` 或 `/modality_config`。

远程推理是可选的。只做数据采集的部署把 `model_protocol` 保持为 `disabled`，或不配置推理 URL。

## 7. 采集与视频字段

客户端通过同一套 MQTT 状态机支持两种采集动作源：

- 默认的同构遥操录制模式，由 `collection_robot` + `collection_teleop` 选择；
- 旧版单臂拖拽模式，由 `teleop` 选择。

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `collection_robot.type` | 无 | `litearm_teleop_mirror`。只读从臂 mirror，持有 `wrist` 和 `front`。 |
| `collection_teleop.type` | 无 | `litearm_teleop_action`。只读主臂和夹爪动作源。 |
| `collection_robot`、`collection_teleop` | 无 | 两段必须同时设置或同时省略。两段的 record source 字段必须完全一致。完整示例和字段表见[数据采集指南](data-collection.zh-CN.md#3-配置客户端)。 |
| `teleop.type` | 无 | `litearm_echo`，旧版被动回显遥操作器。遥操录制模式下省略 `teleop` 或设为 `null`。 |
| `teleop.passive_recording` | `false` | `true` 只记录实测关节姿态，不发送电机目标。 |
| `video_streams` | 空 | 平台窗格名到公开 HTTPS WebRTC URL 的映射。每路相机一项。 |
| `video_streams.left_wrist_camera` | 无 | `wrist` 相机上报的 URL，通常为 `https://<robot-host>:8443`。 |
| `video_streams.head_camera` | 无 | `front` 相机上报的 URL，通常为 `https://<robot-host>:8444`。旧的单条 `left_wrist_camera` 配置提供主机和起始端口，客户端把下一个端口分配给第二路相机。 |
| `video_stream.port` | `8443` | 第一个本地 HTTPS 端口。每增加一路相机使用下一个空闲端口。 |
| `video_stream.bind_host` | `0.0.0.0` | 本地 WebRTC 服务的绑定地址。 |
| `video_stream.fps` | `30` | 提供给平台的帧率。 |
| `video_stream.camera_slots` | 空 | 本地相机名到平台窗格名的覆盖，例如 `{"front": "right_wrist_camera"}`。 |

采集相机由 recorder 独占，因此只有平台连接会话后才有视频画面。客户端不会在采集开始前打开相机。旧版拖拽模式只有一路采集相机，只上报 `left_wrist_camera`；`head_camera` 条目在存在 `front` 相机时生效。

## 8. 密钥

- MQTT 密码只存放在权限 0600 的 `config.local.json`。
- 模型 Token 只存放在 `/etc/litearm/client.env`。
- 不要把任一文件提交到 Git。
- 轮换密钥时编辑文件并重启服务。
- `litearm diag` 会对两个文件脱敏。

## 9. 校验

修改配置后：

```bash
sudo litearm doctor
sudo systemctl restart litearm-robot-client
```

doctor 会校验 JSON 语法、字段类型、设备解析和连通性。配置 `collection_robot` 时，它还会检查参考检出 commit、桥端口、两路相机 selector 和夹爪标定来源。客户端无法加载的配置会让服务在启动时退出；查看 `litearm logs`。
