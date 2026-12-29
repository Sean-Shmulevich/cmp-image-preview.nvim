#!/bin/sh
# A terminal started from a shell inside tmux inherits its variables; drop them
# unless the test really runs in tmux.
[ "$CIP_TMUX" = inner ] || unset TMUX TMUX_PANE
unset SNACKS_KITTY SNACKS_GHOSTTY SNACKS_WEZTERM SNACKS_TMUX
# CIP_NOIMG=1 makes snacks treat the terminal as one without image support.
[ -z "$CIP_NOIMG" ] || export SNACKS_KITTY=false SNACKS_GHOSTTY=false
# Start the isolated test Neovim: run.sh ENGINE SOCKET
root=$(cd "$(dirname "$0")/.." && pwd)
export CIP_RECORD=1 CIP_ENGINE="$1" NVIM_APPNAME=cmp-image-preview-test
export XDG_CONFIG_HOME="$root/.test/config" XDG_DATA_HOME="$root/.test/data" XDG_STATE_HOME="$root/.test/state" XDG_CACHE_HOME="$root/.test/cache"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"
sh "$root/test/fixtures.sh" "$root/.test/fixtures" && cd "$root/.test/fixtures" || exit 1
if [ "$CIP_TMUX" = 1 ]; then # private tmux server, Neovim beside a second pane
  export CIP_TMUX=inner
  exec tmux -L "$(basename "$2" .sock)" -f "$root/test/tmux.conf" new-session "$root/test/run.sh $1 $2" \; split-window -h -d -l 30% "cat readme.txt; exec sleep 100000"
fi
# Leave stderr on the terminal: snacks measures the cell size through it.
exec nvim -u "$root/test/init.lua" --listen "$2" notes.md