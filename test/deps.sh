#!/bin/sh
# Pinned test dependencies, cloned into .deps
set -e
mkdir -p "$(dirname "$0")/../.deps" && cd "$(dirname "$0")/../.deps"
get() { # NAME URL COMMIT
  [ -d "$1" ] && return
  git init -q "$1" && git -C "$1" fetch -q --depth 1 "$2" "$3" && git -C "$1" checkout -q FETCH_HEAD
}
get snacks.nvim https://github.com/folke/snacks.nvim e620d0144be6c3fba16026e94a98d4a56d56f1d1
get nvim-cmp https://github.com/hrsh7th/nvim-cmp fe29aba4117227a6df637bc41e4b4fb4e98864a0
get cmp-path https://github.com/hrsh7th/cmp-path c642487086dbd9a93160e1679a1327be111cbc25
get blink.cmp https://github.com/saghen/blink.cmp 78336bc89ee5365633bcf754d93df01678b5c08f
get mini.completion https://github.com/nvim-mini/mini.completion cdf8bdff3d98b1ef10dde0a3d4e727358fa89d41
get coq_nvim https://github.com/ms-jpq/coq_nvim fae0c35a40af1edd70099f3da384d08013b2b411
get lazy.nvim https://github.com/folke/lazy.nvim bd97f99410c0297f142a22fed82620876ac78a49
