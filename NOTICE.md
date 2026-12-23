# 第三方依赖与验证记录

[MIT 许可](LICENSE)覆盖本项目的原创代码与文档。Padavan 固件、WireGuard 上游项目和第三方程序各自保留原许可。WireGuard 名称与商标归原权利人所有。本项目由社区独立维护。

## 运行组件

v1.0.0 的源码包不含下列可执行文件。安装器从 hiboy 的固件软件源获取 MIPS 小端文件，并在电脑和路由器上检查 SHA-256。摘要固定了测试时使用的具体文件，不能替代上游签名或源码审计。

| 文件及下载源 | 设备上报告的版本 | 上游项目 |
| --- | --- | --- |
| [wg](https://opt.cn2qq.com/opt-file/wg) | `v1.0.20210424-7-g52597c3-dirty` | [wireguard-tools](https://git.zx2c4.com/wireguard-tools/) |
| [wireguard-go](https://opt.cn2qq.com/opt-file/wireguard-go) | `v0.0.20210424` | [wireguard-go](https://git.zx2c4.com/wireguard-go/) |

```text
dc53af1abd1648aa99f9436dcc85c077bf25a5ffbe86e8a1522caa280d4acf54  wg
4fdac856015d58d87f412e16b4d0900ccc123f88e7c6a17493abaac5eb93d1eb  wireguard-go
```

这些是适配旧内核的第三方历史构建。若部署环境要求当前上游版本或可复现的二进制构建，请先独立评估。管理页面运行时使用固件自带的 jQuery、Bootstrap 和 Padavan 页面接口。仓库不分发这些库的副本。

## 实机记录

NEWIFI3 D2，MT7621，512 MiB 版本，hiboy Padavan `3.4.3.9-099_26-03-1`。

- 已验证 SSH 部署、独立扩展菜单、启停、重载、拒绝无效 MTU、保留原配置及闪存读回。
- 两个临时本地接口使用临时密钥完成握手，确认双方均收发数据。
- 外部测试节点未完成握手，未验证公网端到端吞吐、跨重启恢复或长期稳定性。文档截图使用模拟数据，不构成性能测试。
