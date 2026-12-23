[返回首页](../README.md) · [安装教程](INSTALL.md)

# 备份、升级与卸载

在电脑上打开项目目录。以下命令使用 `ROUTER=admin@router.lan`，请替换为实际的用户名与 LAN 地址。操作前先确保能通过局域网直接访问路由器。

## 备份当前配置

保存最初的完整配置文件。若只有路由器上存在原件，使用 SSH 将它导出到项目外的新目录。

```sh
ROUTER=admin@router.lan
umask 077
BACKUP=$(mktemp -d "$HOME/padavan-wg.XXXXXXXX")
ssh "$ROUTER" 'cat /etc/storage/wireguard/wg0.conf' > "$BACKUP/wg0.conf" &&
  test -s "$BACKUP/wg0.conf" && printf 'Saved in %s\n' "$BACKUP"
```

请确认命令成功且原件可用。不要把备份放进 Git 仓库，或把内容粘贴到 Issue。另请使用固件管理页备份路由器设置及存储区。SSH 别名、端口和多网卡场景需沿用安装时的连接方式。

## 暂时恢复默认网络

面板里点击「停止」，或执行以下命令。

```sh
ssh "$ROUTER" /etc/storage/wireguard/Sh99_wireguard.sh stop
```

停止操作清理插件记录的路由和规则。仅当解析文件仍与插件写入的内容一致时才恢复原文件。确认局域网设备可以访问常用服务。要让停用状态跨重启保留，请在面板关闭「自启」。

## 卸载

确认备份成功后，在电脑上运行以下命令。卸载会移除路由器中本插件的配置、菜单挂载和启动钩子，并保存存储区。固件集成模式下，只读镜像中的安装资源仍保留。

```sh
python3 tools/padavan.py uninstall "$ROUTER"
python3 tools/padavan.py check "$ROUTER"
```

预期看到 `Padavan WireGuard removed`，再次检查时不再出现 `Existing installation`。若写入闪存失败，先检查可用空间和错误提示，不要清空存储区。

## 升级或回退

v1.0.0 拒绝覆盖现有目录。先下载目标版本、验证校验值、备份原配置，并在目标目录运行 `fetch`。确认依赖可用后，再用旧版卸载程序移除插件。在新目录使用备份配置重新安装。

```sh
python3 tools/padavan.py install "$ROUTER" --config "$BACKUP/wg0.conf"
python3 tools/padavan.py status "$ROUTER"
```

重装后核对自动启动选项、页面槽位、运行组件存放位置和握手。若要回退，使用之前验证过的版本和原有配置执行同一流程。
