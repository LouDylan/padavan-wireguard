<p align="center">
  <img src="docs/images/cover.svg" alt="Padavan WireGuard · NEWIFI3 D2 · MT7621 · IPv4" width="100%">
</p>

<p align="center">
  <a href="https://github.com/LouDylan/padavan-wireguard/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/LouDylan/padavan-wireguard?color=087e71&amp;label=Release"></a>
  <a href="https://github.com/LouDylan/padavan-wireguard/actions/workflows/checks.yml"><img alt="Plugin checks" src="https://github.com/LouDylan/padavan-wireguard/actions/workflows/checks.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-24659c"></a>
</p>

<p align="center">
  <strong>在 Padavan 后台管理 WireGuard，握手成功后再切换 IPv4 路由。</strong>
</p>
<p align="center">
  <a href="https://github.com/LouDylan/padavan-wireguard/releases/latest">下载最新版</a> ·
  <a href="docs/INSTALL.md">安装教程</a> ·
  <a href="docs/TROUBLESHOOTING.md">故障排查</a> ·
  <a href="docs/FIRMWARE.md">固件集成</a> ·
  <a href="README.en.md">English</a>
</p>

## 为什么在路由器上运行

让一台路由器为局域网设备连接同一个 WireGuard 节点。可以只把访问远端内网的流量送进隧道，也可以接管 IPv4 外网流量。插件直接使用 Padavan 的管理页面，日常启停和查看握手无需登录终端。

![已收到握手并启用路由的示例界面](docs/images/connected.png)

*截图使用插件原页面和模拟数据，地址、流量与时间仅供演示。*

- **看懂连接状态**。页面每 5 秒刷新一次，分别显示握手时间、速率和累计收发量。编辑中的配置保持不变。
- **保留原有网络**。每次新建隧道时，首次有效握手前继续走原网络。已接管路由后若握手超时，会保留现有规则并重试。
- **两种编辑方式**。在表单和配置文本之间切换。已有私钥和预共享密钥用 `__KEEP__` 代替，修改端口无需重填密钥。
- **可离线启动**。空间足够时，安装程序把运行组件保存到闪存。安装和卸载均通过 SSH 完成，不需要重新刷机。

> [!IMPORTANT]
> 首次握手前，普通网络仍可传输流量。插件只处理 IPv4，不提供全程断网保护。需要严格限制出口的环境，请先评估这一行为。

## 兼容范围

| 项目 | v1.0.0 |
| --- | --- |
| 实机 | NEWIFI3 D2，MT7621，512 MiB 版本 |
| 固件 | hiboy Padavan `3.4.3.9-099_26-03-1`，Linux 3.4.113 |
| 配置 | 一个 Interface、一个 Peer、一个 IPv4 客户端地址，支持多个 IPv4 分流网段 |
| 电脑 | macOS 或 Linux，Python 3.9+ 和 OpenSSH |
| 暂不支持 | IPv6 隧道、多节点、服务端、配置中的自定义钩子 |

其他 MT7621 设备需先检查固件接口和可用空间。MT7628 等芯片会被安装程序拦截。

## 快速开始

下载 [Release 里的源码 ZIP](https://github.com/LouDylan/padavan-wireguard/releases/latest)，解压并进入项目目录。在**电脑**上执行下面的命令，把 `router.lan` 换成路由器的 LAN 地址。先在 Padavan 后台开启局域网 SSH，备份现有设置及 `/etc/storage`。

```sh
ROUTER=admin@router.lan
python3 tools/padavan.py check "$ROUTER"
python3 tools/padavan.py fetch
```

确认检测结果包含 `MT7621` 和空闲的 `Advanced_Extensions_app01.asp`。准备好自己的客户端配置，文件放在项目目录外。请先核对 `AllowedIPs`，全局配置会在握手成功后影响整个局域网。

```sh
python3 tools/padavan.py install "$ROUTER" --config "$HOME/wg0.conf"
python3 tools/padavan.py status "$ROUTER"
```

打开 **扩展功能 → WireGuard**。若没有菜单，直接在管理地址后添加 `/Advanced_Extensions_app01.asp`。看到「已握手 · 路由生效」后，从局域网设备访问已配置的远端服务，确认双向收发。

**仍在等待握手？** 先查服务端是否收到连接，再核对端口、公钥配对和上级网络。详细步骤见[连接诊断](docs/TROUBLESHOOTING.md)。

<details>
<summary>查看等待握手时的界面</summary>

![等待首次握手，原网络仍然可用](docs/images/waiting.png)

</details>

## 文档与反馈

| 你要做的事 | 对应指南 |
| --- | --- |
| 选择分流或全局模式，配置开机自启 | [安装与配置](docs/INSTALL.md) · [配置样例](examples/wg0.conf.example) |
| 下载运行组件、验证文件、断网安装 | [安装与配置](docs/INSTALL.md) · [第三方依赖](NOTICE.md) |
| 两台路由器管理地址相同，握手失败，恢复网络 | [故障排查](docs/TROUBLESHOOTING.md) |
| 更新或移除插件 | [升级与卸载](docs/MAINTENANCE.md) |
| 编译固件、运行测试、提交适配记录 | [固件集成](docs/FIRMWARE.md) · [参与贡献](CONTRIBUTING.md) |

欢迎提交[兼容性报告或问题](https://github.com/LouDylan/padavan-wireguard/issues/new/choose)。请只提供设备型号、固件版本、操作步骤和脱敏结果。请勿上传完整配置或后台响应。

本项目是社区维护的独立客户端插件。源码采用 [MIT 许可](LICENSE)，第三方运行组件及商标归各自权利人所有。详见 [NOTICE](NOTICE.md) 和 [更新记录](CHANGELOG.md)。
