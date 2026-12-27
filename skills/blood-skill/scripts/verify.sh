#!/bin/sh
# Verify the blood skill examples against the installed toolchain.
set -eu
cd "$(dirname "$0")/../examples"
blood --version
blood test
blood check
blood lint
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
blood build -o "$tmp/examples"
"$tmp/examples" blood
echo "verify: OK"
