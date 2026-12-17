#!/usr/bin/env bash
# Runs a command, or skips it if the tool is not installed.
# Example: scripts/run-if-installed.sh yamllint platform/

set -euo pipefail

tool="$1"

if ! command -v "$tool" >/dev/null; then
  echo "Skipped: ${tool} is not installed."
  exit 0
fi

echo "Running ${tool}"
"$@"
