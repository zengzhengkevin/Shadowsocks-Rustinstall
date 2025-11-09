#!/bin/bash
# =========================================
#  Shadowsocks-Rust 一键安装 & 管理脚本（终极版）
#  支持: Debian / Ubuntu / CentOS / Alma / Rocky / Arch
#  功能: 安装 / 停止 / 重启 / 卸载 / 状态 / 端口检测 / 生成链接与二维码 / 一键重新展示链接
#  Author: GPT-5 (2025-11-09)
# =========================================
set -euo pipefail

CONFIG_DIR="/etc/shadowsocks-rust"
CONFIG_FILE="$CONFIG_DIR/config.json"
SERVICE_FILE="/etc/systemd/system/shadowsocks-rust.service"
BIN_FILE="/usr/local/bin/ssserver"
SS_VERSION="v1.20.0"

check_cmd(){ command -v "$1" >/dev/null 2>&1; }
need_root(){ [[ $EUID -eq 0 ]] || { echo "❌ 请以 root 权限运行（sudo -i）"; exit 1; }; }
get_ip(){ curl -fsS --max-time 3 ipv4.icanhazip.com || hostname -I | awk '{print $1}'; }

ensure_deps(){
  if check_cmd apt; then
    apt update -y
    apt install -y curl wget tar jq qrencode openssl >/dev/null 2>&1 || true
  elif check_cmd dnf; then
    dnf install -y curl wget tar jq qrencode openssl >/dev/null 2>&1 || true
  elif check_cmd yum; then
    yum install -y curl wget tar jq qrencode openssl >/dev/null 2>&1 || true
  elif check_cmd pacman; then
    pacman -Sy --noconfirm curl wget tar jq qrencode openssl || true
  else
    echo "⚠️ 未识别包管理器，请自行确保 curl/wget/tar/jq/qrencode/openssl 可用"
  fi
}

detect_build(){
  local build="x86_64-unknown-linux-musl"
  if grep -q aes /proc/cpuinfo 2>/dev/null; then
    read -rp "检测到CPU支持AES-NI，是否使用性能更高的 GNU 构建？[Y/n]: " yn
    [[ "${yn:-Y}" =~ ^[Nn]$ ]] || build="x86_64-unknown-linux-gnu"
  fi
  echo "$build"
}

download_ss(){
  local ver="$1" build="$2"
  local url="https://github.com/shadowsocks/shadowsocks-rust/releases/download/${ver}/shadowsocks-${ver}.${build}.tar.xz"
  echo "⬇️ 下载 ssserver: $url"
  rm -f /tmp/ssr.tar.xz /tmp/ssserver
  wget -q -O /tmp/ssr.tar.xz "$url"
  tar -C /tmp -xf /tmp/ssr.tar.xz
  mv -f /tmp/ssserver "$BIN_FILE"
  chmod +x "$BIN_FILE"
}

port_in_use(){ ss -lnptu | awk '{print $5}' | sed 's/.*://g' | grep -qx "$1"; }
random_free_port(){
  local p
  for i in $(seq 1 50); do
    p=$(( (RANDOM % 20000) + 20000 ))
    if ! port_in_use "$p"; then echo "$p"; return 0; fi
  done
  echo 55555
}

gen_password(){
  local method="$1"
  case "$method" in
    2022-blake3-aes-128-gcm) openssl rand -base64 16 | tr -d '\n' ;;
    2022-blake3-aes-256-gcm|2022-blake3-chacha20-poly1305) openssl rand -base64 32 | tr -d '\n' ;;
    *) openssl rand -hex 16 | tr -d '\n' ;;
  esac
}

pick_method(){
  echo "请选择加密算法："
  echo " 1) 2022-blake3-aes-128-gcm  (推荐，解码后16字节密钥)"
  echo " 2) 2022-blake3-aes-256-gcm  (推荐，解码后32字节密钥)"
  echo " 3) 2022-blake3-chacha20-poly1305 (解码后32字节)"
  echo " 4) chacha20-ietf-poly1305 (传统算法，兼容性好)"
  echo " 5) aes-256-gcm (传统算法，兼容性好)"
  read -rp "输入序号 [1-5，默认2]: " sel
  case "${sel:-2}" in
    1) echo "2022-blake3-aes-128-gcm" ;;
    3) echo "2022-blake3-chacha20-poly1305" ;;
    4) echo "chacha20-ietf-poly1305" ;;
    5) echo "aes-256-gcm" ;;
    *) echo "2022-blake3-aes-256-gcm" ;;
  esac
}

check_2022_support(){ "$BIN_FILE" -h 2>/dev/null | grep -q "2022-blake3"; }

write_config(){
  local port="$1" method="$2" password="$3"
  mkdir -p "$CONFIG_DIR"
  cat > "$CONFIG_FILE" <<EOF
{
  "server": "0.0.0.0",
  "server_port": $port,
  "password": "$password",
  "method": "$method",
  "timeout": 300,
  "fast_open": true,
  "mode": "tcp_and_udp"
}
EOF
}

install_service(){
  cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Shadowsocks-Rust Server
After=network.target

[Service]
ExecStart=$BIN_FILE -c $CONFIG_FILE
Restart=on-failure
LimitNOFILE=51200

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable shadowsocks-rust >/dev/null 2>&1 || true
}

allow_firewall(){
  local port="$1"
  if check_cmd ufw; then
    ufw allow "$port"/tcp >/dev/null 2>&1 || true
    ufw allow "$port"/udp >/dev/null 2>&1 || true
  fi
}

show_link(){
  if [[ ! -s "$CONFIG_FILE" ]]; then echo "⚠️ 未找到配置：$CONFIG_FILE"; return 1; fi
  local ip port method password encoded link
  ip="$(get_ip)"
  port="$(jq -r .server_port "$CONFIG_FILE")"
  method="$(jq -r .method "$CONFIG_FILE")"
  password="$(jq -r .password "$CONFIG_FILE")"
  encoded=$(printf "%s:%s@%s:%s" "$method" "$password" "$ip" "$port" | base64 -w0)
  link="ss://${encoded}#Shadowsocks-Rust"
  echo "📡 SS 链接："
  echo "$link"
  echo
  if check_cmd qrencode; then
    echo "📱 扫码导入（Shadowrocket / Stash / Clash）："
    echo "$link" | qrencode -t ANSIUTF8
  fi
}

install_flow(){
  need_root
  ensure_deps

  local build method password port
  build=$(detect_build)
  download_ss "$SS_VERSION" "$build"

  method=$(pick_method)
  if [[ "$method" == 2022-* ]] && ! check_2022_support; then
    echo "⚠️ 当前二进制不支持 2022 系列，回退为 chacha20-ietf-poly1305"
    method="chacha20-ietf-poly1305"
  fi

  password=$(gen_password "$method")
  port=$(random_free_port)
  echo "使用随机可用端口：$port"

  write_config "$port" "$method" "$password"
  install_service
  allow_firewall "$port"

  systemctl restart shadowsocks-rust || true
  sleep 2

  if systemctl is-active --quiet shadowsocks-rust; then
    echo "✅ Shadowsocks-Rust 已启动成功"
    if ss -lnptu | grep -q ":$port "; then
      echo "🟢 端口 $port 正在监听（TCP/UDP）"
    else
      echo "⚠️ 未检测到端口监听，请检查防火墙或宿主环境"
    fi
    echo
    show_link
  else
    echo "❌ 启动失败，以下是最近日志："
    journalctl -u shadowsocks-rust -n 50 --no-pager || true
  fi
}

stop_flow(){ systemctl stop shadowsocks-rust && echo "🛑 已停止"; }
restart_flow(){ systemctl restart shadowsocks-rust && echo "🔄 已重启"; }
status_flow(){ systemctl --no-pager status shadowsocks-rust || true; }
uninstall_flow(){
  need_root
  read -rp "确认卸载并删除所有文件？[y/N]: " yn
  [[ "${yn:-N}" =~ ^[Yy]$ ]] || { echo "已取消"; return; }
  systemctl stop shadowsocks-rust || true
  systemctl disable shadowsocks-rust || true
  rm -f "$SERVICE_FILE" "$BIN_FILE"
  rm -rf "$CONFIG_DIR"
  systemctl daemon-reload
  echo "🧹 已卸载并清理"
}
port_check(){
  read -rp "请输入要检查的端口: " p
  if ss -lnptu | grep -q ":$p "; then
    echo "⚠️ 端口 $p 被占用："
    ss -lnptu | grep ":$p " || true
  else
    echo "✅ 端口 $p 可用"
  fi
}
show_config(){ [[ -s "$CONFIG_FILE" ]] && cat "$CONFIG_FILE" || echo "⚠️ 未找到配置文件"; }

menu(){
  clear
  echo "========= Shadowsocks-Rust 管理脚本 ========="
  echo "1️⃣  安装 / 重新安装"
  echo "2️⃣  停止服务"
  echo "3️⃣  重启服务"
  echo "4️⃣  卸载 / 删除"
  echo "5️⃣  查看运行状态"
  echo "6️⃣  检查端口占用"
  echo "7️⃣  查看配置文件"
  echo "8️⃣  生成链接与二维码（不重装）"
  echo "0️⃣  退出"
  echo "============================================="
  read -rp "请选择 [0-8]: " opt
  case "${opt:-0}" in
    1) install_flow ;;
    2) stop_flow ;;
    3) restart_flow ;;
    4) uninstall_flow ;;
    5) status_flow ;;
    6) port_check ;;
    7) show_config ;;
    8) show_link ;;
    0) exit 0 ;;
    *) echo "❌ 无效选项" ;;
  esac
}

menu
