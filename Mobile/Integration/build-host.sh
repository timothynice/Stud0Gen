#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
mkdir -p output/mobile-integration
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
  ../Reach/Shared/*.swift ../Reach/Mac/Stud0GenService.swift \
  Mobile/Integration/Host.swift -parse-as-library -o output/mobile-integration/host
codesign --force --sign - output/mobile-integration/host
