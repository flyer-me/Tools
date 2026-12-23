#!/usr/bin/env bash
# CachyOS (KDE Plasma Wayland) fcitx5 中文输入一键修复
#   - 修复 systemd --user 会话缺少输入法环境变量，导致 Steam 等 XWayland 应用无法切换/上屏中文
#   - 配置 fcitx5 为 英文(us) + 拼音，并让候选词窗口跟随系统深/浅色与强调色
# 用法：bash cachyos-fcitx5-setup.sh    （用普通用户运行，结束后重新登录一次）
set -euo pipefail

if [[ ${EUID} -eq 0 ]]; then
  echo "请用普通用户运行（脚本只在缺少软件包时调用 sudo）" >&2
  exit 1
fi

# ---------- 1. 安装缺失的 fcitx5 组件 ----------
missing=()
for pkg in fcitx5 fcitx5-chinese-addons fcitx5-gtk fcitx5-qt; do
  pacman -Qq "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
done
if ((${#missing[@]})); then
  echo "安装缺失软件包：${missing[*]}"
  sudo pacman -S --needed --noconfirm "${missing[@]}"
fi

CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="$CFG/fcitx5"
BACKUP="$CONF/backup-$(date +%Y%m%d-%H%M%S)"
backup() {
  local f dest
  for f in "$@"; do
    [[ -e $f ]] || continue
    local rel="${f#"$HOME"/}"
    rel="${rel#/}"
    dest="$BACKUP/$rel"
    mkdir -p "$(dirname "$dest")"
    cp -a "$f" "$dest"
  done
}

# ---------- 2. 输入法环境变量 ----------
# 关键：Plasma Wayland 会话由 systemd --user 拉起，必须通过 environment.d 注入；
# 仅写 /etc/environment 会因 pam_env 在 pam_systemd 之后执行而丢失。
ENV_D="$CFG/environment.d/50-fcitx.conf"
PLASMA_ENV="$CFG/plasma-workspace/env/fcitx.sh"
backup "$ENV_D" "$PLASMA_ENV"
mkdir -p "$(dirname "$ENV_D")" "$(dirname "$PLASMA_ENV")"
cat > "$ENV_D" <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
EOF
# 兜底：不经过 systemd 启动的 Plasma 子进程也能拿到变量
cat > "$PLASMA_ENV" <<'EOF'
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
EOF
chmod +x "$PLASMA_ENV"

# 立即写入当前 systemd 用户会话，新启动的应用无需注销即可继承
if systemctl --user set-environment GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx \
     XMODIFIERS=@im=fcitx SDL_IM_MODULE=fcitx 2>/dev/null; then
  echo "已更新当前会话环境变量"
else
  echo "提示：当前无法连接 systemd --user，变量将在下次登录生效"
fi

# ---------- 3. 让 KDE Wayland 使用 fcitx5 并配置拼音 ----------
if command -v kwriteconfig6 >/dev/null 2>&1; then
  backup "$CFG/kwinrc"
  kwriteconfig6 --file kwinrc --group Wayland --key InputMethod \
    /usr/share/applications/org.fcitx.Fcitx5.desktop
  kwriteconfig6 --file kwinrc --group Wayland --key VirtualKeyboardMode 1
fi

mkdir -p "$CONF/conf"
PROFILE="$CONF/profile"
# 已有包含拼音的配置不覆盖，仅全新或非拼音配置时写入默认方案
if [[ ! -f $PROFILE ]] || ! grep -q '^Name=pinyin$' "$PROFILE"; then
  backup "$PROFILE"
  cat > "$PROFILE" <<'EOF'
[Groups/0]
Name=默认
Default Layout=us
DefaultIM=pinyin

[Groups/0/Items/0]
Name=keyboard-us

[Groups/0/Items/1]
Name=pinyin
Layout=cn

[GroupOrder]
0=默认
EOF
fi

# ---------- 4. 候选词窗口跟随系统主题 ----------
CLASSIC="$CONF/conf/classicui.conf"
backup "$CLASSIC"
cat > "$CLASSIC" <<'EOF'
Theme=default
UseDarkTheme=True
UseAccentColor=True
EOF

# 用 KDE Breeze Dark/Light 配色覆盖 fcitx5 自带主题，保持视觉一致
THEMES="$DATA/fcitx5/themes"
SYS_THEMES=/usr/share/fcitx5/themes
backup "$THEMES/default" "$THEMES/default-dark"
rm -rf "$THEMES/default" "$THEMES/default-dark"
mkdir -p "$THEMES"
cp -r "$SYS_THEMES/default" "$SYS_THEMES/default-dark" "$THEMES/"

# default-dark -> Breeze Dark：背景 #232629、边框 1px、文字 #fcfcfc、强调色 #3daee9
sed -i \
  -e 's/^Color=#000000$/Color=#232629/' \
  -e 's/^BorderColor=#404040$/BorderColor=#1b1e20/' \
  -e 's/^BorderWidth=2$/BorderWidth=1/' \
  -e 's/^NormalColor=#e0e0e0$/NormalColor=#fcfcfc/' \
  -e 's/^HighlightCandidateColor=#e0e0e0$/HighlightCandidateColor=#ffffff/' \
  -e 's/^HighlightColor=#e0e0e0$/HighlightColor=#fcfcfc/' \
  -e 's/^HighlightBackgroundColor=#606060$/HighlightBackgroundColor=#3daee9/' \
  -e 's/^Color=#606060$/Color=#3daee9/' \
  -e 's/^Color=#c0c0c0$/Color=#3a3d41/' \
  "$THEMES/default-dark/theme.conf"

# default -> Breeze Light：背景 #eff0f1、文字 #232629
sed -i \
  -e 's/^Color=#ffffff$/Color=#eff0f1/' \
  -e 's/^BorderColor=#c0c0c0$/BorderColor=#bdc3c7/' \
  -e 's/^BorderWidth=2$/BorderWidth=1/' \
  -e 's/^NormalColor=#000000$/NormalColor=#232629/' \
  -e 's/^Color=#808080$/Color=#3daee9/' \
  -e 's/^Color=#c0c0c0$/Color=#c8c9ca/' \
  "$THEMES/default/theme.conf"

# 尽量让当前会话立即应用（失败不影响，重新登录后一定生效）
if command -v qdbus6 >/dev/null 2>&1; then
  qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
fi
if command -v fcitx5-remote >/dev/null 2>&1 && fcitx5-remote --check >/dev/null 2>&1; then
  fcitx5-remote -r >/dev/null 2>&1 || true
  gdbus call --session --dest org.fcitx.Fcitx5 --object-path /controller \
    --method org.fcitx.Fcitx.Controller1.ReloadAddonConfig classicui >/dev/null 2>&1 || true
fi

echo
echo "配置完成！请注销并重新登录（或重启），之后完全退出并重新打开 Steam。"
echo "原有配置已备份到：$BACKUP"
