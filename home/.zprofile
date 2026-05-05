export XDG_RUNTIME_DIR=/run/user/1000
export LIBSEAT_BACKEND=seatd
export PIPEWIRE_RUNTIME_DIR=/run/user/1000
export PATH=/home/jacobus/.local/bin:/home/jacobus/.npm-global/bin:/usr/local/sbin:/usr/local/bin:/usr/bin:/opt/bin:/usr/lib/llvm/22/bin:/usr/lib/llvm/21/bin:/home/jacobus/.spicetify:/home/jacobus/.cargo/bin
exec dbus-run-session niri --session
