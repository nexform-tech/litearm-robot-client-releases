[English](setup.md) | 简体中文

本页指向 LiteArm Robot Client 的安装流程。客户端通过 Linux 便携安装包部署在 LiteArm 机器人主机上。

# 安装

按[部署指南](deployment.zh-CN.md)操作。指南覆盖前置条件、安装包校验、安装、配置、服务启动和首次平台确认。

下载 Release 安装包后的最短流程：

```bash
sudo ./install.sh
sudo litearm setup
sudo litearm doctor
sudo systemctl enable --now litearm-robot-client
```

0.8.0 中，`litearm setup` 会以 `configuration is invalid: KeyError: 'opencv'` 退出且不写文件。改用[部署指南](deployment.zh-CN.md)中的“向导失败时的手工配置”。
