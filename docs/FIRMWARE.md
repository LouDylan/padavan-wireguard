[返回首页](../README.md) · [第三方依赖](../NOTICE.md)

# 将安装资源集成到 Padavan 固件

适用于已有 Padavan 构建环境的维护者。普通用户使用 [SSH 安装](INSTALL.md) 即可。

## 在打包 rootfs 之前

等待构建系统生成包含 `www/` 和 `sbin/mtd_storage.sh` 的目标根文件系统。完成固件文件安装后，在生成 SquashFS 镜像之前执行以下命令。把 `ROOTFS` 改为构建目录，切勿指定主机根目录。

```sh
ROOTFS=/path/to/staged/rootfs
python3 tools/padavan.py fetch
sh tools/integrate.sh "$ROOTFS" .runtime
```

集成脚本检查文件摘要与根目录结构，将插件文件和两个二进制程序复制到 `/usr/share/padavan-wireguard/`。已有同名目录时退出。脚本不会编译内核、生成刷机镜像或写入客户端配置。

继续使用原构建工具打包。维护者需要核对压缩后镜像与机型分区的尺寸，确认固件保留 TUN、iptables 相关模块、BusyBox 工具、扩展页面和控制台 API。重新分发包含第三方文件的镜像前，请单独核查这些文件的授权与源代码提供要求。

## 在目标路由器上启用

刷入并完成首次初始化后，先核实 `app01` 为空，用受信任的 SSH 通道把客户端配置放在路由器仅管理员可读的临时目录。示例假设配置已在 `/tmp/pwg-private/wg0.conf`。在路由器终端运行以下命令。

```sh
cd /usr/share/padavan-wireguard
sh install.sh app01 /tmp/pwg-private/wg0.conf
/etc/storage/wireguard/Sh99_wireguard.sh status
```

确认输出包含 `runtime: rom`。确认配置已保存后移除临时副本。保留原始配置的安全备份。

## 验收范围

本仓库测试过集成脚本向暂存目录写入文件，并核对了组件摘要。未发布整机固件，也未在实体设备上验证重新编译镜像的冷启动。请在你维护的机型上补测启动、WAN 重新上线、防火墙重载、断线与卸载。
