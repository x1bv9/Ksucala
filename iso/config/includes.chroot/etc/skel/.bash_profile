# Ksucala: start Sway automatically on tty1 (no display manager, no mouse).
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx
export SDL_IM_MODULE=fcitx
export XDG_CURRENT_DESKTOP=sway

if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    mkdir -p "$HOME/Pictures"
    # Try hardware rendering first; if Sway fails (e.g. VirtualBox
    # graphics), retry with the software renderer so the desktop
    # still comes up instead of a black screen.
    sway >"$HOME/.sway.log" 2>&1 || \
        WLR_RENDERER=pixman WLR_NO_HARDWARE_CURSORS=1 sway >>"$HOME/.sway.log" 2>&1
    echo "Sway exited. Log: ~/.sway.log"
fi
