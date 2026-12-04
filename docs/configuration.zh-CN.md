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
| `robot.enable_on_startup` | `true` | MQTT 启动前使能机械臂并保持当前姿态。 |
| `robot.enable_on_connect` | `true` | 操作连接时使能机械臂。 |
| `robot.disable_on_disconnect` | `false` | 操作断开后保持机械臂使能。 |
| `robot.zero_gravity_on_collection` | `true` | 采集期间进入拖拽示教模式。 |
| `robot.cameras.wrist.index_or_path` | `auto` | `auto` 按 USB 身份解析；也接受 by-id 路径。 |
| `robot.cameras.wrist.width` | `640` | 采集宽度。 |
| `robot.cameras.wrist.height` | `480` | 采集高度。 |
| `robot.cameras.wrist.fps` | `30` | 采集帧率。 |
| `robot.gripper_channel` | `can0` | LiteGrip 使用的 SocketCAN 接口。`gripper_present=false` 时忽略。 |
| `robot.gripper_can_id` | `8` | LiteGrip CAN ID。 |

安装夹爪时，必须提供实测的负载质量和质心。配置向导不测量这些值。只有在服务已停止且数值已知时，才用 `sudo litearm arm payload <kg> <x> <y> <z>` 写入。

## 4. 数据字段

| 字段 | 默认值 | 说明 |
| --- | --- | --- |
| `dataset.root` | `/var/lib/litearm/datasets` | 数据集根目录。放在有足够空间的磁盘上。 |
| `dataset.fps` | `30` | 录制帧率。 |
| `dataset.video` | `true` | 编码视频。 |
| `dataset.action_source` | `previous_state` | 用同一 episode 中上一帧成功记录的状态标注当前帧。 |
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
| `inference.model_protocol` | `auto` | `auto`、`gr00t_http`、`http_json`、`openpi_websocket` 或 `disabled`。 |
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
| `teleop.type` | `litearm_echo`，被动回显遥操作器。 |
| `teleop.passive_recording` | `true` 只记录实测关节姿态，不发送电机目标。 |
| `video_streams.left_wrist_camera` | 平台上报给浏览器的公开 URL，使用 `https://<robot-host>:8443`。 |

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
