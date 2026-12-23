[返回首页](../README.md) · [故障排查](TROUBLESHOOTING.md) · [升级与卸载](MAINTENANCE.md)

# 在 Padavan 上安装 WireGuard

适用场景是路由器作为客户端，局域网设备通过它访问一个远端节点。需要已有的 WireGuard 服务端和可用客户端配置。插件不提供节点，也不需要刷入固件镜像。

## 1. 先确认能恢复网络

- 从 LAN 口或路由器自己的 Wi-Fi 登录。保留一条本地管理路径，尽量避免经待修改的远程隧道安装。
- 在固件中备份设置和存储区。安装会修改启动、WAN 上线和防火墙脚本，并用 `mtd_storage.sh save` 保存整个存储区。备份可能含密钥，请在本地妥善保管。
- 启用局域网 SSH，记下管理地址、用户名和端口。只需 LAN 访问。
- 电脑需要 macOS 或 Linux、Python 3.9 以上、OpenSSH 和解压工具。Python 脚本仅使用标准库。

## 2. 下载并验证

从 [v1.0.0 Release](https://github.com/LouDylan/padavan-wireguard/releases/tag/v1.0.0) 下载 `padavan-wireguard-1.0.0.zip` 和 `SHA256SUMS` 到同一个目录。以下命令校验的是项目发布的 ZIP，GitHub 自动生成的归档字节不同。

```sh
# macOS
shasum -a 256 -c SHA256SUMS

# Linux 也可使用
sha256sum -c SHA256SUMS
```

看到 `OK` 后，在电脑终端解压并进入目录。把示例中的主机名换成自己的 LAN 地址。

```sh
unzip padavan-wireguard-1.0.0.zip
cd padavan-wireguard-1.0.0
ROUTER=admin@router.lan
python3 tools/padavan.py check "$ROUTER"
```

首次连接请核实 SSH 主机指纹。非标准端口在每条连接路由器的命令后加 `--port 2222`，其中 `2222` 替换为实际值。检查命令只读取信息。

| 观察项 | 继续安装前要确认的内容 |
| --- | --- |
| CPU 与固件 | MT7621、MIPS 小端、带扩展页面的 Padavan。实测版本见首页 |
| 网络 | 有 IPv4 默认网关，LAN 桥为 `br0`，`wg0` 未被其他程序占用 |
| 工具 | TUN 可用，存在 `/www/console_response.asp`、OpenSSL、iptables、flock 和固件存储脚本 |
| 页面 | 输出 `Empty slot: /www/Advanced_Extensions_app01.asp`。若空位为 app02，下文的安装命令加 `--slot app02` |
| 路由器存储 | 留意 `/etc` 和 `/tmp` 可用空间。临时目录要能容纳存储区的未压缩归档和压缩副本 |
| 已有安装 | 出现 `Existing installation` 时先看[升级步骤](MAINTENANCE.md) |

检测可列出多个空闲页面。实际安装会再次核对页面大小和挂载状态。若没有空闲页面，优先检查扩展占用情况。显式使用 `--slot adbyby` 会临时覆盖已停用的 Adbyby 页面，不能同时用于两种插件。

## 3. 准备运行组件和配置

```sh
python3 tools/padavan.py fetch
```

安装工具会从固件软件源下载 `wg` 和 `wireguard-go` 到 `.runtime/`，并校验两份 SHA-256。成功时会显示 `Both runtime files verified.`。要在离线环境安装，可以在联网电脑上先执行 `fetch --bin-dir ./runtime`，把整个 runtime 目录传到安装电脑，安装时指定 `--bin-dir ./runtime`。详见[来源与校验值](../NOTICE.md)。

**使用你自己的原始客户端配置。** 将它保存在项目外，例如 `$HOME/wg0.conf`，再执行 `chmod 600 "$HOME/wg0.conf"`。[样例文件](../examples/wg0.conf.example)中的地址和密钥是占位数据。

| 字段 | 填写方式 |
| --- | --- |
| `Address` | 只填一个 IPv4 CIDR，建议 `/32`。插件按主机地址配置接口 |
| `PrivateKey` / `PublicKey` | 前者是客户端私钥，后者是服务端公钥。服务端应登记对应的客户端公钥 |
| `PresharedKey` | 仅在双方已约定时填写，不需要时删掉整行 |
| `Endpoint` | IPv4 或能解析出 IPv4 的主机名，加实际 UDP 端口 |
| `AllowedIPs` | 远端网段用逗号分隔，最多 32 个。不要与本地管理网段重叠 |
| `DNS` | 全局模式下可填 1 至 3 个 IPv4 地址。分流模式保留当前系统 DNS |
| `MTU` / `PersistentKeepalive` | MTU 默认为 1380，允许 576 至 1500。保活间隔按节点配置填写 |

配置最大 8 KiB，只能包含一个 `[Interface]` 和一个 `[Peer]`。删除 `PostUp`、`Table`、IPv6 地址等不支持的字段后再导入，并先确认删除这些字段不会改变你的使用需求。

### 选择路由模式

- **分流**。例如 `AllowedIPs = 10.8.0.0/24`，只有匹配这一远端网段的流量进入隧道。建议先从分流验证。
- **全局 IPv4**。单独填写 `AllowedIPs = 0.0.0.0/0`。握手后安装两条 /1 路由并为远端保留直连路径。LAN 到 WAN 的直接 IPv4 转发受限，配置 DNS 后还会重定向来自 LAN 的普通 TCP/UDP 53 查询。

首次握手前继续使用原网络。隧道已经接管路由后，如果长时间没有新握手，既有路由和防火墙规则可能使外网暂时不可用。需要恢复时使用「停止」。未接管 IPv6、加密 DNS 或其他接口上的全部流量。

## 4. 安装

```sh
python3 tools/padavan.py install "$ROUTER" --config "$HOME/wg0.conf"
```

默认模式为 `--runtime auto`。写入闪存期间请保持供电并等待程序退出，存储区较大时可能需要几分钟。

| 选项 | 重启后的行为 |
| --- | --- |
| `auto` | 空间足够则保存到闪存，否则使用 RAM 模式 |
| `flash` | 要求将运行组件保存到闪存。空间不足则中止，适合离线启动 |
| `ram` | 重启后需要从软件源下载用户态程序并核对摘要 |

安装器会测量压缩后的存储区大小。闪存模式安装前要求 `/etc` 至少有 1900 KiB 可用，且分区能额外容纳 1,800,000 字节。部分 NEWIFI3 D2 的 `/etc` 是大小为 21452 KiB 的 tmpfs。若符合脚本限定的挂载布局、可用空间不足 1 MiB 且空闲内存超过 64 MiB，插件会把该 tmpfs 上限增加 2 MiB。闪存分区大小不变。

## 5. 验证

1. 看到 `Installed /Advanced_Extensions_app01.asp (runtime: flash)` 或对应槽位、存储模式的输出，说明安装流程完成。
2. 在「扩展功能 → WireGuard」打开面板，或使用安装输出的路径。如果同一地址对应两台路由器，先看[双网卡说明](TROUBLESHOOTING.md)。
3. 执行 `python3 tools/padavan.py status "$ROUTER"`，检查最近握手和双向计数。
4. 从局域网设备访问目标网段中已知可用的服务。分流模式请用网段内的目标测试。「隧道 Ping」固定从 wg0 访问 `119.29.29.29`，不涵盖该地址的分流配置即使正常也可能 Ping 失败。

![配置界面示例，使用保留地址和模拟密钥占位符](images/settings.png)

页面中的 `__KEEP__` 只用于保留路由器已存密钥。不要把面板中的脱敏文本当作配置备份。关闭开机自启后，手动启停仍可用。手动停止只影响当前运行周期，若希望重启后也保持停止，请同时关闭自启。
