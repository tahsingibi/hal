#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -parse-as-library -module-cache-path .build/check-cache Sources/Language.swift Sources/Changelog.swift scripts/localize-appcast.swift -o .build/localize-appcast
.build/localize-appcast "$@"
