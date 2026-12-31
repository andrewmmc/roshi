#!/usr/bin/env bash
# Regenerates Roshi.xcodeproj from project.yml and fails if the committed
# project differs, so project.yml stays the source of truth.
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  brew install xcodegen
fi

xcodegen generate --quiet

if ! git diff --quiet -- Roshi.xcodeproj; then
  echo "::error::Roshi.xcodeproj is out of date. Run 'xcodegen generate' and commit the result."
  git --no-pager diff --stat -- Roshi.xcodeproj
  exit 1
fi

echo "Roshi.xcodeproj matches project.yml"
