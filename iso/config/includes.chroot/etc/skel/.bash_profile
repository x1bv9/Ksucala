# Ksucala: start Sway automatically on tty1 (no display manager, no mouse).
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
export XDG_CURRENT_DESKTOP=sway

if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    mkdir -p "$HOME/Pictures"
    exec sway
fi
