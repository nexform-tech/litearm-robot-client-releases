[English](README.md) | 简体中文

LiteArm Robot Client 是运行在机器人主机上的现场服务，负责把 LiteArm 机械臂接入 LiteArm 云平台，完成 MQTT 设备连接、同构遥操录制、数据集上传和远程推理。本仓库发布 Linux 便携安装包和客户文档。

# LiteArm Robot Client

## 支持系统

| 系统 | 状态 |
| --- | --- |
| Ubuntu 22.04 x86_64 | 已验证基线 |
| Ubuntu 24.04 x86_64 | CI 已验证；安装后执行 `litearm doctor` |
| Ubuntu 26.04 x86_64 | CI 已验证；安装后执行 `litearm doctor` |

安装包内置 Python 3.11，不需要系统预装 Python。

## 安装

从 Release 页面下载最新安装包和校验文件：

把 `VERSION` 设为 Release 页面显示的版本。示例使用 `0.1.0`：

```bash
VERSION=0.1.0
BASE="https://github.com/nexform-tech/litearm-robot-client-releases/releases/download/v${VERSION}"
curl -fLO "${BASE}/litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
curl -fLO "${BASE}/SHA256SUMS"
grep "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz" SHA256SUMS | sha256sum -c -
tar -xzf "litearm-robot-client-${VERSION}-linux-x86_64-py311.tar.gz"
cd "litearm-robot-client-${VERSION}-linux-x86_64-py311"
sudo ./install.sh
```

然后配置并启动服务：

```bash
sudo litearm setup
sudo litearm doctor
sudo systemctl enable --now litearm-robot-client
```

### 免交互快捷启动

[`scripts/quickstart.sh`](scripts/quickstart.sh)（从本仓库下载）用于跳过配置向导启动已安装的客户端。
已有配置时，它只执行 `litearm doctor` 并启动服务：

```bash
sudo ./scripts/quickstart.sh
```

新机器需要配置时，把
[`scripts/quickstart.env.example`](scripts/quickstart.env.example) 复制到私有文件，
按设备注册页填写，然后执行：

```bash
chmod 600 /root/litearm-quickstart.env
sudo ./scripts/quickstart.sh --env-file /root/litearm-quickstart.env
```

脚本通过标准输入读取密码，以 0600 权限写入配置；除非完成安全检查后显式传入
`--enable-motion`，否则运动门控保持关闭。整个过程不会交互提问。

连接硬件前请先阅读[部署指南](docs/deployment.zh-CN.md)。

## 数据采集

默认采集模式录制上游同构遥操过程。上游进程持有两条臂、两个夹爪和伺服环；客户端录制从臂状态、主臂目标以及 `wrist`、`front` 两路相机画面，不打开从臂串口或夹爪 CAN。配置方式和采集流程见[数据采集使用指南](docs/data-collection.zh-CN.md)。

## 文档

- [文档索引](docs/index.zh-CN.md)
- [部署指南](docs/deployment.zh-CN.md)
- [数据采集使用指南](docs/data-collection.zh-CN.md)
- [单臂拖拽采集](docs/single-arm-collection.zh-CN.md)
- [配置参考](docs/configuration.zh-CN.md)
- [运维手册](docs/operations.zh-CN.md)
- [故障排查](docs/troubleshooting.zh-CN.md)
- [安全说明](docs/safety.zh-CN.md)

## 支持

联系支持前先生成诊断包：

```bash
sudo litearm diag --output /tmp/litearm-diag.tar.gz
```

诊断包会脱敏 MQTT 密码、模型 Token 和云凭据。请把诊断包和 `litearm version` 的输出一起发给 LiteArm 支持人员。

## 许可证

Apache License 2.0，见 [LICENSE](LICENSE)。
