# Shadowsocks-Rust 一键安装 & 管理脚本（终极版）

> 一键安装、自动检测端口、生成 `ss://` 链接与二维码，支持 2022 系列加密。  
> 适配 Debian / Ubuntu / CentOS / Alma / Rocky / Arch 等主流发行版。

## ✨ 功能特性
- ✅ 一键安装 Shadowsocks-Rust（自动选择 MUSL/GNU 构建）
- ✅ 安装后自动检测端口监听与服务状态
- ✅ 自动生成 `ss://` 链接并显示终端二维码（Shadowrocket/Clash/Stash 可扫码）
- ✅ 支持 2022 系列加密（自动匹配正确密钥长度）
- ✅ 交互式菜单：安装 / 停止 / 重启 / 卸载 / 状态 / 端口检查 / 展示链接

## 🚀 快速开始
```bash
chmod +x Shadowsocks-Rust.sh
sudo ./Shadowsocks-Rust.sh
```
按提示选择加密方式，脚本会自动：  
1) 安装 `ssserver` → 2) 生成配置 → 3) 启动服务 → 4) 输出链接与二维码

## 🧠 支持的加密方式
| 方式 | 密钥要求（Base64 解码后） |
|---|---|
| `2022-blake3-aes-128-gcm` | 16 字节 |
| `2022-blake3-aes-256-gcm` | 32 字节 |
| `2022-blake3-chacha20-poly1305` | 32 字节 |
| `chacha20-ietf-poly1305` | 任意字符串 |
| `aes-256-gcm` | 任意字符串 |

> 脚本会在 2022 系列加密下**自动生成**符合长度要求的密钥。

## 🧩 常用命令
- 查看状态：`systemctl status shadowsocks-rust --no-pager`
- 查看端口：`ss -lnptu | grep ssserver`
- 查看配置：`cat /etc/shadowsocks-rust/config.json`
- 查看日志：`journalctl -u shadowsocks-rust -n 50 --no-pager`

## 🗑️ 卸载
菜单选择 `4`，或执行：
```bash
sudo systemctl stop shadowsocks-rust
sudo systemctl disable shadowsocks-rust
sudo rm -f /etc/systemd/system/shadowsocks-rust.service
sudo rm -rf /etc/shadowsocks-rust
sudo rm -f /usr/local/bin/ssserver
sudo systemctl daemon-reload
```

## ⚠️ 故障排查
- `status=78/CONFIG`：算法与密码长度不匹配（见上表）。
- `signal=ABRT`：更换 MUSL 版本或降级到 v1.18.1。
- 无监听端口：排查防火墙或宿主网络限制。

## 📄 许可证
MIT
