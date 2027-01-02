#!/bin/sh
set -e
cd "$(dirname "$0")/.."
for file in *.lua; do luajit -bl "$file" > /dev/null; done
for test in tests/*.lua; do
    echo "== $test"
    luajit "$test"
done
