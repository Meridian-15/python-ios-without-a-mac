#!/bin/bash
# Compiles an unsigned Release iphoneos .app bundle from Briefcase's generated Xcode project.
# Proves device arm64 compilation and Python framework embedding work with no Apple account.
set -euo pipefail
# shellcheck source=ci/common.sh
. "$(dirname "$0")/common.sh"

app_name="$(briefcase_meta app_name || true)"
formal_name="$(briefcase_meta formal_name || true)"
xcodeproj="$(briefcase_meta xcodeproj || true)"

if [ -z "$xcodeproj" ] || [ ! -d "$xcodeproj" ]; then
  stop "Missing Briefcase Xcode project" "Run ci/prepare.sh before ci/build-unsigned.sh."
fi

work="$(mktemp -d "$TEMP/ios-unsigned-$RUN.XXXXXX")"
trap 'rm -rf "${work:?}"' EXIT

echo "=== Building unsigned Release iphoneos bundle ==="
# Briefcase's "Process Python libraries" phase runs codesign against $EXPANDED_CODE_SIGN_IDENTITY.
# Setting it to "-" uses an ad-hoc signature so the phase completes with no Apple certificate.
xcodebuild build \
  -project "$xcodeproj" \
  -target "$formal_name" \
  -configuration Release \
  -sdk iphoneos \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="-" \
  EXPANDED_CODE_SIGN_IDENTITY="-" \
  EXPANDED_CODE_SIGN_IDENTITY_NAME="-" \
  DEVELOPMENT_TEAM="" \
  SYMROOT="$work/symroot" \
  OBJROOT="$work/objroot" \
  -quiet

app="$(find_app_bundle "$work/symroot/Release-iphoneos" "$formal_name" || true)"
if [ -z "$app" ] || [ ! -d "$app" ]; then
  stop "Unsigned Release .app bundle was not created" "Expected a .app bundle under $work/symroot/Release-iphoneos."
fi

mkdir -p ci-out
out_zip="ci-out/${app_name}-unsigned.app.zip"
rm -f "$out_zip"
ditto -c -k --keepParent "$app" "$out_zip"

ls -lh "$out_zip"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  printf '### Unsigned Release device bundle\n\n- Target: `%s` (`iphoneos`, arm64)\n- Artifact: `ios-unsigned-app` (`%s`)\n' \
    "$formal_name" "$(basename "$out_zip")" >> "$GITHUB_STEP_SUMMARY"
fi
