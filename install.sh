#!/bin/sh
# Ksucala セットアップ: Debian / Ubuntu 向け
# パッケージを入れて、設定を ~/.config へ配置する。
# 既存の設定がある場合は日時付きでバックアップする。
set -eu

cd "$(dirname "$0")"

echo "== パッケージをインストールします =="
sudo apt update
sudo apt install -y \
    sway swaybg swaylock xwayland waybar fuzzel foot mako-notifier grim wl-clipboard \
    qutebrowser yazi neovim \
    fcitx5 fcitx5-mozc \
    python3-gi gir1.2-gtk-3.0 gir1.2-gtklayershell-0.1 \
    fonts-noto-cjk brightnessctl

echo "== 設定を配置します =="
stamp=$(date +%Y%m%d-%H%M%S)
for app in sway waybar foot fuzzel; do
    if [ -e "$HOME/.config/$app" ]; then
        mv "$HOME/.config/$app" "$HOME/.config/$app.bak-$stamp"
        echo "既存の ~/.config/$app をバックアップしました"
    fi
    mkdir -p "$HOME/.config/$app"
    cp -r "config/$app/." "$HOME/.config/$app/"
done

mkdir -p "$HOME/.config/ksucala" "$HOME/Pictures" "$HOME/.local/bin"
cp docs/keybindings.txt "$HOME/.config/ksucala/keybindings.txt"
cp keyboard-map/keyboard_map.py "$HOME/.local/bin/keyboard_map.py"
chmod +x "$HOME/.local/bin/keyboard_map.py"

# キーボードマップがキー入力を読むために input グループへの追加が必要
if ! id -nG "$USER" | grep -qw input; then
    echo "キーボードマップ用に $USER を input グループへ追加します"
    sudo usermod -aG input "$USER"
    echo "（反映には再ログインが必要です）"
fi

echo
echo "完了。ログアウトして、ログイン画面で Sway セッションを選んでください。"
echo "ログイン後は Super + / でキーバインド一覧が開きます。"
