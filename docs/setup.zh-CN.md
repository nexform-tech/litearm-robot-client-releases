[English](setup.md) | 简体中文

本页指向 LiteArm Robot Client 的安装流程。客户端通过 Linux 便携安装包部署在 LiteArm 机器人主机上。

# 安装

按[部署指南](deployment.zh-CN.md)操作。指南覆盖前置条件、安装包校验、安装、配置、服务启动和首次平台确认。

配置向导覆盖单相机拖拽模式，流程见[单臂拖拽采集使用指南](single-arm-collection.zh-CN.md)。使用默认的同构遥操录制模式时，安装完成后继续阅读[数据采集使用指南](data-collection.zh-CN.md)。

下载 Release 安装包后的最短流程：

```bash
sudo ./install.sh
sudo litearm setup
sudo litearm doctor
sudo systemctl enable --now litearm-robot-client
```
