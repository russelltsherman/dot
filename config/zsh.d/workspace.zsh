#!/usr/bin/env zsh

workspace() {
    local NAME="$1"
    local DIR="$HOME/src/github.com/$1"

    terminal-open $DIR -c "herdr session attach $NAME"
    fork-open $(find $(cd $DIR && pwd) -mindepth 1 -type d -exec test -e '{}/.git' \; -print -prune)
}
