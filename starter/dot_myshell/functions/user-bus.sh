# SSH and IDE shells can miss the environment of an existing user session.
# Respect custom runtime directories and never point a client at another user's bus.
if [[ -z "${XDG_RUNTIME_DIR:-}" || -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    _terminal_setup_runtime="${XDG_RUNTIME_DIR:-/run/user/$EUID}"
    if [[ "$_terminal_setup_runtime" == /* && -O "$_terminal_setup_runtime" &&
          -S "$_terminal_setup_runtime/bus" && -O "$_terminal_setup_runtime/bus" ]]; then
        export XDG_RUNTIME_DIR="$_terminal_setup_runtime"
        export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
    fi
    unset _terminal_setup_runtime
fi
