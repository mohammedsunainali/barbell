#!/bin/zsh
# Builds the engine and prints only what matters.
cd "${0:A:h}/../BarbellCore"
swift ${1:-build} ${@:2} 2>&1 | grep -E "^/.*(error|warning):|error:|✘|✔ Test run|Test run with|Compiling|Build complete" | grep -v "SwiftCompile" | sed 's/\x1b\[[0-9;]*m//g; s|/Users.*/Sources/BarbellCore/||' | sort -u | head -${LINES_MAX:-40}
