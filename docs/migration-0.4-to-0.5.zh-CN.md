[English](migration-0.4-to-0.5.md) | 简体中文

本指南把已有的 LiteArm Robot Client 主机从 0.4.x 迁移到 0.5.0，并在接入机械臂之前准备好默认的同构遥操录制模式。面向已经运行 0.4.x、现在需要遥操数采的现场工程师和集成商。

# 迁移到 0.5.0 同构遥操数采

## 1. 适用范围

满足以下条件时使用本指南：

- 主机运行 0.4.x 客户端安装包，服务单元名为 `litearm-robot-client`。
- 目标流程是默认的同构遥操录制模式，不是旧版单臂拖拽模式。
- 主机后续要连接主臂、从臂、两条独立 CAN 总线上的夹爪，以及 `wrist` 和 `front` 两路相机。

全新主机不要直接套用本指南。先按[部署指南](deployment.zh-CN.md)完成安装，再回到这里启用采集模式。

## 2. 0.5.0 的变化

| 项目 | 0.4.x 默认 | 0.5.0 遥操采集 |
| --- | --- | --- |
| 采集选择 | `teleop: {type: litearm_echo}` | `collection_robot` 和 `collection_teleop` |
| 动作来源 | `dataset.action_source=previous_state` | `dataset.action_source=current_action` |
| 相机 | 仅 `wrist` | `wrist` 和 `front`，都使用显式 selector |
| 机械臂归属 | 客户端可使能并运动机械臂 | 上游遥操持有两条臂，客户端只读 |
| 运动门控 | 向导可能开启 | `robot.enable_on_startup=false` 和 `enable_on_connect=false` |
| 录制来源 | 本机回显遥操作器 | `127.0.0.1:17449` 上的桥 |
| 固定代码 | 仅安装包 | 参考检出 `316355c` 和遥操 `975e337` |
| 数据集规则 | 上一帧状态作为 action | 主臂目标作为 action，从臂状态作为 observation |

本模式下客户端不会打开从臂 CDC 串口或夹爪 CAN 总线。它录制桥数据流、两路相机和 v2.1 数据集。

## 3. 已完成的接入真机前工作

2026-12-09 在没有机械臂、相机和 CAN 的准备主机上完成了以下检查。下表区分已验证结果和必须在目标主机执行的步骤。

| 检查 | 结果 |
| --- | --- |
| 准备主机 | Ubuntu 22.04.5 LTS，x86_64，`/` 剩余 407 GiB |
| 已安装客户端 | 0.4.0；服务已启用，但因为没有 `/etc/litearm/config.local.json` 而反复重启 |
| 准备主机上的服务状态 | 检查后已停止；因为禁用需要交互式认证，仍保持 enabled |
| 0.4.0 采集支持 | 不存在：安装包中没有 `collection_robot` 或 `collection_teleop` |
| 最新 Release | v0.5.0，安装包 `litearm-robot-client-0.5.0-linux-x86_64-py311.tar.gz`，465,514,058 字节 |
| GitHub API 提供的安装包摘要 | `sha256:42a1db7acf906524b08e0528deb87d0da92ebf83b4431b5f9dc5b08a19a1e574` |
| 功能源码 | `litearm-adb-integration` commit `311a042`（v0.5.0） |
| 官方示例配置 | `examples/litearm-teleop-record.json` 已用 0.5.0 schema 解码通过 |
| 配置测试 | `test_teleop_record_collection.py` 8 项通过 |
| 参考 commit | `316355cc17ad9a7dc6084a6ce4fff18989d26866` 存在，包含 `_hardware/record/source.py` |
| 遥操 commit | `975e337f30ee6a390079f1e88e8c0c26d72c0405` 存在；桥会拒绝其他上游版本 |
| 参考标记 | 固定 commit 中没有 `REFERENCE_COMMIT` 文件；必须用脚本暂存或保留 `.git` |
| 新增资产 | `scripts/teleop-collection.example.json`、`scripts/preflight-teleop-host.sh`、`scripts/stage-teleop-reference.sh` |

准备主机没有安装 0.5.0 或解析任何设备。它停止了未配置的 0.4.0 服务；由于禁用单元需要交互式认证，下面的迁移步骤仍包含 `systemctl disable`。

## 4. 开始之前

准备：

- 目标主机和机器人的物理访问权限，物理急停必须在可触及范围内。
- 0.5.0 Release 安装包和 `SHA256SUMS`，或 LiteArm 支持人员提供的私有下载地址。
- 固定的 `lerobot_robot_litearm` 检出，确认 commit 为 `316355cc17ad9a7dc6084a6ce4fff18989d26866`。
- 固定的 `litearm-teleop-isomorphic` 检出，确认 commit 为 `975e337f30ee6a390079f1e88e8c0c26d72c0405`。
- 设备注册信息：设备 ID、MQTT 主机、端口、用户名和密码。
- 从臂 LiteGrip 的实测标定和负载参数。
- 数据集文件系统至少 20 GiB 可用空间。

改动前记录当前状态：

```bash
litearm version
systemctl is-active litearm-robot-client
if [[ -f /etc/litearm/config.local.json ]]; then
  sudo cp -a /etc/litearm/config.local.json "/root/config.local.json.0.4.x.$(date +%Y%m%d)"
fi
```

服务正在反复重启时，先停止它：

```bash
sudo systemctl disable --now litearm-robot-client
```

## 5. 迁移步骤

### 5.1 停止旧服务并备份

```bash
sudo systemctl disable --now litearm-robot-client
if [[ -f /etc/litearm/config.local.json ]]; then
  sudo cp -a /etc/litearm/config.local.json /root/config.local.json.0.4.x
fi
if [[ -d /var/lib/litearm/calibration ]]; then
  sudo cp -a /var/lib/litearm/calibration /root/litearm-calibration.0.4.x
fi
```

保留已有数据集。不要删除旧拖拽模式的 `taskDir`；0.5.0 采集模式必须使用新的 `taskDir`。

### 5.2 安装主机依赖

```bash
sudo apt-get update
sudo apt-get install -y ffmpeg curl libgl1 can-utils
if apt-cache show libglib2.0-0t64 >/dev/null 2>&1; then
  sudo apt-get install -y libglib2.0-0t64
else
  sudo apt-get install -y libglib2.0-0
fi
```

只有安装 LiteGrip 夹爪时才需要 `can-utils`。Ubuntu 24.04 及以后版本使用 `libglib2.0-0t64`。

### 5.3 升级客户端到 0.5.0

```bash
sudo litearm update --version 0.5.0
litearm version
```

升级会把新版本并行安装到旧版本旁边，切换 `/opt/litearm-robot-client/current` 并重启服务。新配置安装前服务可能启动失败，这是预期行为。

如果手工下载了安装包，先校验再安装：

```bash
grep "litearm-robot-client-0.5.0-linux-x86_64-py311.tar.gz" SHA256SUMS | sha256sum -c -
```

发布渠道为私有时，先在 `/etc/litearm/client.env` 设置 `LITEARM_RELEASE_TOKEN`。

### 5.4 暂存固定的参考检出

在一台已有 `lerobot_robot_litearm` 检出、且包含固定 commit 的机器上，把本仓库的 `scripts/` 目录复制到目标主机，然后执行：

```bash
sudo ./scripts/stage-teleop-reference.sh \
  --source /path/to/lerobot_robot_litearm
```

脚本导出 commit `316355c`，写入 `/opt/litearm/reference/lerobot_robot_litearm/REFERENCE_COMMIT`，不会修改源检出。默认目标路径与示例配置一致。

如果目标主机需要自己拉取检出：

```bash
git clone https://github.com/nexform-tech/lerobot_robot_litearm.git /tmp/lerobot_robot_litearm
git -C /tmp/lerobot_robot_litearm checkout 316355cc17ad9a7dc6084a6ce4fff18989d26866
sudo ./scripts/stage-teleop-reference.sh --source /tmp/lerobot_robot_litearm
rm -rf /tmp/lerobot_robot_litearm
```

不要把该包安装进客户端虚拟环境。客户端直接从暂存目录导入录制层，并在使用前校验 commit。

### 5.5 准备上游遥操环境

桥运行在独立的 Python 3.10 环境中。不要把它安装进客户端虚拟环境；两个发行包都提供 `litegrip`，其中一个会遮蔽另一个。

```bash
python3.10 -m venv /opt/litearm-teleop/.venv
/opt/litearm-teleop/.venv/bin/pip install \
  'liteteleop @ git+https://github.com/nexform-tech/litearm-teleop-isomorphic.git@975e337f30ee6a390079f1e88e8c0c26d72c0405'
/opt/litearm-teleop/.venv/bin/pip check
```

确认安装版本：

```bash
/opt/litearm-teleop/.venv/bin/python - <<'PY'
import json
from importlib.metadata import distribution

print(json.loads(distribution("liteteleop").read_text("direct_url.json"))["vcs_info"]["commit_id"])
PY
```

输出必须是 `975e337f30ee6a390079f1e88e8c0c26d72c0405`。桥启动器使用固定参考检出中的 `tools/teleop_record_bridge.py`。

### 5.6 安装采集配置

从本仓库的模板开始：

```bash
sudo install -m 0600 -o litearm -g litearm \
  scripts/teleop-collection.example.json /etc/litearm/config.local.json
sudoedit /etc/litearm/config.local.json
```

替换所有 `REPLACE_WITH_*` 值。保持以下规则：

- `robot.id` 等于 `mqtt.robot_id`。
- `robot.enable_on_startup=false`，`robot.enable_on_connect=false`。
- `robot.zero_gravity_on_collection=false`。
- `collection_robot` 和 `collection_teleop` 的 record source 字段完全一致。
- `dataset.action_source=current_action`，`dataset.vcodec=h264`。
- `collection_robot.cameras` 恰好包含 `wrist` 和 `front`，使用互不相同的 by-id selector，640x480、30 fps。
- `reference_commit` 为 `316355cc17ad9a7dc6084a6ce4fff18989d26866`。
- `record_host=127.0.0.1`，`record_port=17449`，除非有意把桥放在远端。
- 8 维验收目标下 `require_gripper=true`。
- `inference.allow_remote_motion=false`。

安装该文件后**不要**再运行 `litearm setup`。向导会重写旧拖拽模式的默认值，组合后的配置无法通过校验。如果需要向导生成 MQTT 字段，先运行向导，再用准备好的文件覆盖结果。

### 5.7 运行接入真机前检查

```bash
sudo ./scripts/preflight-teleop-host.sh
```

接入真机前的预期结果：

- 客户端版本、schema 解码、固定参考 commit、两路相机 selector 和 source 一致性为 `PASS`。
- 缺少 `/dev/ttyACM*`、`/dev/v4l/by-id`、CAN 接口、桥端口 `17449`、标定和数据集根目录时为 `WARN`。
- 没有 `FAIL`。仍有 `FAIL` 说明配置或暂存的参考检出尚未准备好。

`litearm doctor` 会执行相同的配置解码，并额外检查设备和连通性。接入真机前它会报告设备缺失；用 preflight 的结果区分配置问题和硬件缺失。

### 5.8 真机接入当天的顺序

1. 连接两条臂和两路相机，核对从臂 CDC 路径和相机 by-id selector。
2. 拉起夹爪 CAN 总线。使用部署记录中的总线名；示例把 `can0` 分配给从臂，把 `can1` 分配给主臂：

   ```bash
   sudo ip link set can0 up type can bitrate 1000000
   sudo ip link set can1 up type can bitrate 1000000
   ```

3. 在遥操环境中启动主臂进程。把 CDC 路径和 CAN 名称替换为部署记录中的值：

   ```bash
   /opt/litearm-teleop/.venv/bin/python -m liteteleop \
     --role master --cdc /dev/serial/by-id/usb-LiteArm_LEADER-if00 --gcan can1
   ```

4. 在从臂主机上，从固定参考检出的根目录启动桥。替换 CDC 路径和 `LEADER_HOST`：

   ```bash
   cd /path/to/lerobot_robot_litearm
   TELEOP_PY=/opt/litearm-teleop/.venv/bin/python
   env -u PYTHONPATH -u LD_LIBRARY_PATH "$TELEOP_PY" \
     tools/teleop_record_bridge.py \
     --cdc /dev/serial/by-id/usb-LiteArm_FOLLOWER-if00 \
     --peer LEADER_HOST --jport 17447 --arm-id armA --record-port 17449
   ```

5. 在从臂 GUI 中连接、设置负载、使能、启动遥操，确认稳定跟随。
6. 运行 `sudo litearm doctor`，处理所有 `FAIL`。
7. 启动客户端：

   ```bash
   sudo systemctl enable --now litearm-robot-client
   litearm status
   litearm logs -f
   ```

8. 先跑一次短会话，再开始正式采集。

### 5.9 平台会话

平台按以下顺序驱动录制器：

```text
teleop.connect -> teleop.confirm_connection -> teleop.start_recording
-> 操作 -> teleop.stop_recording -> teleop.disconnect -> teleop.upload
```

`teleop.stop_recording` 后先等待 `Encoded N video(s)` 日志，再断开或上传。会话流程、视频窗格和常见问题见[数据采集使用指南](data-collection.zh-CN.md)；完整配置示例见[配置参考](configuration.zh-CN.md#完整采集配置示例)。

### 5.10 回滚

需要回到上一个版本时：

```bash
sudo systemctl disable --now litearm-robot-client
sudo litearm rollback
litearm version
sudo cp -a /root/config.local.json.0.4.x /etc/litearm/config.local.json
sudo systemctl start litearm-robot-client
```

回滚会恢复上一个已安装版本，并保留 `/etc/litearm` 和 `/var/lib/litearm`。用 `current_action` 录制的数据集与 0.4.x 拖拽模式不兼容；请归档保留，回滚后不要复用同一个 `taskDir`。

## 6. 迁移检查清单

- [ ] 已安装 0.5.0，`litearm version` 显示正确版本。
- [ ] 旧服务已停止，旧配置已备份。
- [ ] 固定参考 commit 已暂存到 `/opt/litearm/reference/lerobot_robot_litearm`。
- [ ] 遥操环境报告的 upstream commit 为 `975e337`。
- [ ] `/etc/litearm/config.local.json` 中没有 `REPLACE_WITH_*`。
- [ ] `preflight-teleop-host.sh` 没有 `FAIL`。
- [ ] 两路相机使用互不相同的显式 selector。
- [ ] `teleop.connect` 之前桥已在 `127.0.0.1:17449` 监听。
- [ ] 第一次平台会话成功保存 episode，并编码两路视频。
- [ ] 每次上电测试时物理急停都可触及。

## 7. 迁移相关故障

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 服务每隔几秒重启 | 配置缺失或无效 | 运行 `litearm logs`；用 `preflight-teleop-host.sh` 解码 |
| 报 `Unknown field collection_robot` 或解码失败 | 客户端仍是 0.4.x | 升级到 0.5.0 |
| 报 `reference plugin commit mismatch` | 检出错误或缺少 `REFERENCE_COMMIT` | 重新运行 `stage-teleop-reference.sh` |
| 报 `cannot determine the reference commit` | 复制时丢失 `.git` 或标记 | 写入包含固定 SHA 的 `REFERENCE_COMMIT` |
| `teleop.connect` 返回 400 | 桥未运行或帧过期 | 确认稳定跟随后启动桥；检查 `127.0.0.1:17449` |
| 日志报 upstream SHA 不匹配 | 遥操不是 `975e337` | 重新安装固定遥操版本 |
| 运行 `litearm setup` 后配置失效 | 向导重写了拖拽模式默认值 | 恢复准备好的文件；不要再运行向导 |
| 数据集上传被拒绝 | `action_source`、相机、codec 不符合契约，或数据集为空 | 使用新的 `taskDir`、`current_action`、两路相机和 `h264`；上传前至少录制一条 episode |
| 报 `ffmpeg encoding failed` | 服务路径上没有系统 `ffmpeg` | 安装系统包并重启 |

## 8. 相关文档

- [数据采集使用指南](data-collection.zh-CN.md)：会话流程、数据位置、视频和常见问题。
- [单臂拖拽采集](single-arm-collection.zh-CN.md)：旧版零重力拖拽模式。
- [配置参考](configuration.zh-CN.md)：所有客户端字段。
- [部署指南](deployment.zh-CN.md)：安装和首次平台确认。
- [故障排查](troubleshooting.zh-CN.md)：现象到处理的对照表。
- [安全说明](safety.zh-CN.md)：物理边界和验收检查。
