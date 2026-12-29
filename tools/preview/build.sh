#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
cc -std=c11 -O2 -Wall -Wextra -Werror tools/preview/main.c \
  -lavformat -lavcodec -lavutil -lswscale -o "${1:?output path required}"
