#!/bin/bash
# Redraws the shield's pictures after Lumi or the fence changes.
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
swiftc -parse-as-library -o "$build/render" Tools/render-shield-art.swift ../Fence/UI/MascotView.swift App/Design/PicketFence.swift App/Design/MacCompatibility.swift
"$build/render" ShieldConfiguration/Assets.xcassets
