[English](configuration.md) | 简体中文

本参考列出 `/etc/litearm/config.local.json` 中客户可见的字段，并说明密钥的存放方式。配置向导会写入该文件；只有在向导未覆盖你的场景时才手工编辑。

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

无夹爪、单个腕部相机、启用远程推理的配置：

```json
{
  "robot": {
    "type": "litearm_grip_camera",
    "id": "80B21061",
    "port": null,
    "gripper_present": false,
    "calibration_dir": "/var/lib/litearm/calibration",
    "enable_on_startup": true,
    "enable_on_connect": true,
    "zero_gravity_on_collection": true,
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
    "action_source": "next_state"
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
    "passive_recording": false
  },
  "video_streams": {
    "left_wrist_camera": "https://robot-host:8443"
  }
}
```

`litearm setup` 成功时会写入真实密码。0.8.0 中，它会在写入前以 `configuration is invalid: KeyError: 'opencv'` 退出；按[部署指南](deployment.zh-CN.md)手工创建文件。不要把密码复制到工单、聊天或文档中。

配置向导默认关闭运动门控。完成安全检查后执行 `sudo litearm setup --enable-motion` 开启启动保持和远程运动。0.8.0 中向导不写文件，改为在配置文件中手工设置相同的字段。上面的示例展示的是开启后的状态。

### 带 LiteGrip 的零重力配置

已安装 LiteGrip、并希望零重力采集时夹爪柔顺手拖时，使用下面的 robot 段：

```json
"robot": {
  "type": "litearm_grip_camera",
  "id": "80B21061",
  "port": null,
  "gripper_present": true,
  "calibration_dir": "/var/lib/litearm/calibration",
  "gripper_channel": "can1",
  "gripper_mount": "normal",
  "gripper_enable_on_connect": false,
  "enable_on_startup": false,
  "enable_on_connect": true,
  "zero_gravity_on_collection": true,
  "cameras": {
    "wrist": {
      "type": "opencv",
      "index_or_path": "auto",
      "width": 640,
      "height": 480,
      "fps": 30
    }
  }
}
```

`gripper_channel` 用 `ip -br link` 中的实际接口名（例如 `can1`）。`gripper_mount` 要与夹爪安装方向一致（`normal` 或 `reverse`），或替换为 `gripper_calibration_path` 和实测文件。保持 `teleop.passive_recording=false`。

## 3. 机器人字段

下表中的默认值是客户端 schema 默认值。`litearm setup` 写入不同值时，会在说明中注明。

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `robot.type` | `litearm_grip_camera` | 机器人插件名。保持该值。 |
| `robot.id` | 无 | 平台注册的设备 ID。 |
| `robot.port` | `null` | 串口。`null` 自动选择 STM32 CDC 设备。 |
| `robot.gripper_present` | `true` | `false` 暴露 `joint1.pos` 到 `joint7.pos`，并禁用 LiteGrip 操作。配置向导默认选 No（`false`）。 |
| `robot.calibration_dir` | `null` | 每台设备独立的标定文件。`litearm setup` 写入 `/var/lib/litearm/calibration`。 |
| `robot.enable_on_startup` | `false` | MQTT 启动前使能机械臂并保持当前姿态。`litearm setup --enable-motion` 会设为 `true`。 |
| `robot.enable_on_connect` | `false` | 操作连接时使能机械臂。`litearm setup --enable-motion` 会设为 `true`。 |
| `robot.gripper_enable_on_connect` | `false` | 操作连接时使能 LiteGrip。`gripper_present=true` 且 `zero_gravity_on_collection=false` 时必须与 `robot.enable_on_connect` 相同；零重力拖拽模式下可以设为 `false`，让夹爪保持柔顺、可手动开合。 |
| `robot.startup_payload_mass_kg` | `null` | 实测末端负载质量，单位 kg。安装夹爪并开启启动使能时必填。 |
| `robot.startup_payload_com_m` | `null` | 法兰坐标系下的实测负载质心，`[x, y, z]`，单位米。 |
| `robot.disable_on_disconnect` | `false` | 操作断开后保持机械臂使能。 |
| `robot.zero_gravity_on_collection` | `false` | 采集期间进入拖拽示教模式。配置向导会写入 `true`。采集期间需要 `enable_on_connect=true` 且 `teleop.passive_recording=false`。 |
| `robot.cameras.wrist.index_or_path` | `auto` | `auto` 按 USB 身份解析；也接受 by-id 路径。 |
| `robot.cameras.wrist.width` | `640` | 采集宽度。 |
| `robot.cameras.wrist.height` | `480` | 采集高度。 |
| `robot.cameras.wrist.fps` | `30` | 采集帧率。 |
| `robot.gripper_channel` | `can0` | LiteGrip 使用的 SocketCAN 接口。用 `ip -br link` 读取实际名称；有多个 CAN 适配器的主机可能枚举为 `can1` 或更高。接口必须为 UP。`gripper_present=false` 时忽略。 |
| `robot.gripper_can_id` | `8` | LiteGrip CAN ID。 |
| `robot.gripper_calibration_path` | `null` | 实测 LiteGrip 标定 JSON 的绝对路径。`gripper_present=true` 时与 `robot.gripper_mount` 二选一。 |
| `robot.gripper_mount` | `null` | 已安装 LiteGrip 的标定模板：`normal` 或 `reverse`。与 `robot.gripper_calibration_path` 二选一。模板是标称值；有实测文件时优先使用文件。 |

`gripper_present=true` 时，必须设置且只设置一个标定来源。把实测 LiteGrip 标定 JSON 放到 `/var/lib/litearm/calibration/`，并把 `robot.gripper_calibration_path` 设为它的绝对路径。没有实测文件时，把 `robot.gripper_mount` 设为与夹爪安装方向一致的模板。随包配置模板使用 `gripper_mount: normal`；有实测文件时替换为 `gripper_calibration_path`。客户端不会拉起 SocketCAN 接口：先用 `ip -br link` 确认接口名，设置 `robot.gripper_channel`，并在启动服务前把接口置为 UP。

零重力拖拽模式（`robot.zero_gravity_on_collection=true`）下，可以在 `robot.enable_on_connect=true` 且 `teleop.passive_recording=false` 时把 `robot.gripper_enable_on_connect` 设为 `false`。客户端会以零力矩使能夹爪，可手动开合；不要通过禁用电机来让夹爪变松。

`zero_gravity_on_collection=true` 时，连接成功后日志应出现 `zero-gravity drag-teach active`。机械臂保持姿态不浮起时，检查 `enable_on_connect` 是否为 `true`，以及是否重启了服务。夹爪仍然抵抗手动开合时，`gripper_enable_on_connect` 仍为 `true`。

安装夹爪时，必须提供实测的负载质量和质心。配置向导会在开启运动时询问这些值，但测量只能由操作人员完成。客户端启动时会在机械臂未使能的状态下应用配置值，并在使能前校验回读值。维护时可使用 `sudo litearm arm payload <kg> <x> <y> <z>` 应用相同的值。

`robot.calibration_dir`、`robot.gripper_calibration_path`、`dataset.root` 和 `inference.inference_log_path` 必须使用绝对路径。`litearm setup` 会写入 `/var/lib/litearm` 下的路径；手工编辑时使用相对路径，会相对服务目录解析，并可能在升级时被替换。

`litearm doctor` 会按服务启动时相同的 schema 解码整个配置文件。未知字段、类型错误，或零重力模式之外机械臂与夹爪使能开关不一致等组合错误，都会报告为 `configuration decode` 失败。

0.8.0 中，合法的 OpenCV 相机配置也会被报为 `configuration decode: KeyError: 'opencv'`。修改文件前先查看 `litearm logs` 中的服务启动结果；参见[故障排查](troubleshooting.zh-CN.md)。

## 4. 数据字段

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `dataset.root` | `/var/lib/litearm/datasets` | 数据集根目录。放在有足够空间的磁盘上。 |
| `dataset.fps` | `30` | 录制帧率。 |
| `dataset.video` | `true` | 编码视频。 |
| `dataset.action_source` | `current_action` | `current_action` 用本帧状态；`previous_state` 用上一帧状态；`next_state` 用下一帧成功记录的状态，`litearm setup` 写入该值。同一数据集只能使用一种规则；切换规则时新建数据集。 |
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
| `inference.model_protocol` | `auto` | `auto`、`http_json`、`pi05_http`、`openpi_websocket`、旧版 `gr00t_http` 或 `disabled`。 |
| `inference.model_family` | `auto` | `auto`、`gr00t`、`pi0` 或 `generic`。 |
| `inference.model_url_override` | 空 | 本地覆盖推理服务 URL。留空时使用操作下发的 URL。 |
| `inference.gr00t_predict_path` | `/act_multi_steps` | 动作块端点。 |
| `inference.action_chunk_execute_steps` | `8` | 执行 8 步后请求下一个 16 步动作块，让剩余缓冲覆盖 30 Hz 下的模型延迟。 |
| `inference.request_timeout_s` | `10.0` | 单次请求超时。 |
| `inference.max_action_age_s` | `0.5` | 动作块最大时效。 |
| `inference.max_arm_delta_rad` | `0.15` | 单步机械臂最大变化量。 |
| `inference.auth_token_env` | `LITEARM_MODEL_API_KEY` | 保存模型 Token 的环境变量名。 |

远程推理是可选的。只做数据采集的部署把 `model_protocol` 保持为 `disabled`，或不配置推理 URL。

## 7. 遥操作与视频字段

| 字段 | 说明 |
| --- | --- |
| `teleop.type` | `litearm_echo`，回显遥操作器。 |
| `teleop.passive_recording` | `true` 只记录实测关节姿态，不发送电机目标。`robot.enable_on_connect=true` 时必须设为 `false`；`litearm_echo` 会拒绝该组合。 |
| `video_streams.left_wrist_camera` | 平台上报给浏览器的公开 URL，使用 `https://<robot-host>:8443`。 |

### 视频流

只有 `video_streams` 非空时，客户端才会为每个相机启动一个 HTTPS WebRTC 服务。平台把配置的视频窗格上报给操作员浏览器，浏览器通过 TCP 8443 直连机器人。启动服务和进入零重力拖拽都不依赖视频流。

```json
"video_streams": {
  "left_wrist_camera": "https://192.168.1.20:8443"
},
"video_stream": {
  "port": 8443,
  "bind_host": "0.0.0.0",
  "fps": 30,
  "cert_dir": ".tmp/video-certs"
}
```

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `video_stream.port` | `8443` | URL 未指定端口时使用的 HTTPS 端口。 |
| `video_stream.bind_host` | `0.0.0.0` | 本地绑定地址。 |
| `video_stream.fps` | `30` | 视频流帧率。 |
| `video_stream.cert_dir` | `.tmp/video-certs` | 证书目录，相对服务工作目录解析。 |
| `video_stream.camera_slots` | `{}` | 覆盖相机对应的平台窗格名。默认 `wrist` 对应 `left_wrist_camera`，`front` 对应 `head_camera`。 |

- URL 主机必须能被操作员浏览器访问。只有浏览器运行在机器人主机上时，`127.0.0.1` 才可用。
- 使用两个相机时，前置相机使用 `head_camera` 和同一主机上的下一个端口（`8444`），除非显式提供 URL 或设置 `camera_slots`。
- 客户端在 `cert_dir` 下生成自签名证书，覆盖 URL 主机、`localhost` 和主机本地 IP。首次连接前，在浏览器打开 `https://<robot-host>:8443/` 并接受证书，平台视频窗格才能连上。
- 对操作员网络放行 TCP 8443 入站。`video_streams` 为空时，客户端不向平台上报视频流，视频窗格保持空白。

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

doctor 会校验 JSON 语法、字段类型、设备解析和连通性。客户端无法加载的配置会让服务在启动时退出；查看 `litearm logs`。
