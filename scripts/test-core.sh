#!/usr/bin/env bash
# Builds and tests MiloCore on Linux via the official Swift 6.2 Docker image (or natively if swift exists).
set -euo pipefail
cd "$(dirname "$0")/../MiloCore"
if command -v swift >/dev/null 2>&1; then
  swift build && swift test
else
  docker run --rm -v "$PWD":/w -w /w swift:6.2 bash -c "swift build --build-path /tmp/build && swift test --build-path /tmp/build"
fi
