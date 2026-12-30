#!/bin/bash
# Generates the iOS Xcode project with Briefcase (downloads Python.xcframework and iOS wheels).
set -euo pipefail
# shellcheck source=ci/common.sh
. "$(dirname "$0")/common.sh"

app_name="$(briefcase_meta app_name || true)"
formal_name="$(briefcase_meta formal_name || true)"
xcodeproj="$(briefcase_meta xcodeproj || true)"

if [ -z "$app_name" ] || [ -z "$xcodeproj" ]; then
  stop "Invalid pyproject.toml" "Expected [tool.briefcase.app.<name>] in ${CI_PYPROJECT:-pyproject.toml}."
fi

echo "Python: $(python3 --version)"
echo "Briefcase: $(briefcase --version)"
xcodebuild -version

if [ -d "$xcodeproj" ] && [ "${CI_FORCE_CREATE:-0}" != "1" ]; then
  echo "Reusing generated Xcode project: $xcodeproj"
  exit 0
fi

echo "=== Running briefcase create iOS --no-input -a $app_name ==="
briefcase create iOS --no-input -a "$app_name"

if [ ! -d "$xcodeproj" ]; then
  stop "Briefcase did not create $xcodeproj" "Check pyproject.toml and the Briefcase output above."
fi

echo "Generated Xcode project for $formal_name at $xcodeproj"
