#!/bin/bash
# Redraws the shield's pictures after a mascot or the fence changes.
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
swiftc -parse-as-library -o "$build/render" Tools/render-shield-art.swift ../Fence/Models/MascotCharacter.swift ../Fence/UI/MascotFigure.swift ../Fence/UI/MascotView.swift App/Design/PicketFence.swift App/Design/MacCompatibility.swift
cp -R ../Fence/Resources/Mascots "$build/Mascots"
"$build/render" ShieldConfiguration/Assets.xcassets
