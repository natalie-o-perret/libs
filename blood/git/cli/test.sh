#!/bin/sh
# Exercise the compiled Blood CLI against an independent Git implementation.
set -eu
bgit=${1:?pass the path to the bgit executable}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
repo="$temp/example.git"
export GIT_AUTHOR_NAME='Bloody Git tester' GIT_AUTHOR_EMAIL='test@example.org'
"$bgit" --help | grep -Fx 'Bloody Git'
"$bgit" init "$repo"
printf 'one\n' > "$temp/input"
first=$("$bgit" commit "$repo" main src/test.txt "$temp/input" initial)
test "$(git -C "$repo" rev-parse HEAD)" = "$first"
"$bgit" branch "$repo" topic
"$bgit" branch "$repo" | grep -Fx '* main'
printf 'two\n' > "$temp/input"
next=$("$bgit" commit "$repo" topic src/test.txt "$temp/input" 'second line')
"$bgit" diff "$repo" main topic | grep -Fx '+two'
test "$("$bgit" merge "$repo" main topic)" = "$next"
"$bgit" show "$repo" HEAD:src/test.txt | cmp - "$temp/input"
"$bgit" log "$repo" | grep -F 'second line'
git -C "$repo" fsck --strict
git clone -q "$repo" "$temp/clone"
printf 'three\n' >> "$temp/clone/src/test.txt"
"$bgit" status "$temp/clone" | grep -Fx ' M src/test.txt'
git -C "$temp/clone" -c user.name=Tester -c user.email=test@example.org commit -qam 'from Git'
git -C "$temp/clone" push -q
git -C "$repo" gc --quiet
"$bgit" show "$repo" main | grep -Fx '+three'
"$bgit" show "$repo" main:src/test.txt | cmp - "$temp/clone/src/test.txt"
if "$bgit" merge "$repo" main topic; then
    echo 'Unexpected non-fast-forward' >&2
    exit 1
fi
git -C "$repo" fsck --strict
"$bgit" commit-many "$repo" main batch a "$temp/input" b "$temp/input"
test "$(git -C "$repo" diff --name-only HEAD~ HEAD | wc -l)" -eq 2
"$bgit" rm "$repo" main a remove
test "$(git -C "$repo" ls-tree --name-only HEAD -- a b)" = b
git -C "$repo" fsck --strict
