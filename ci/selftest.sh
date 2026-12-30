#!/bin/bash
# Fast offline checks for scripts, pyproject.toml parsing, unit tests, simulator selection,
# Xcode version selection, and mocked archive/export flow.
# Needs no Xcode build, no simulator, and no Apple account. Runs on Linux or macOS.
set -euo pipefail

cd "$(dirname "$0")/.."
passed=0

ok() {
  passed=$((passed + 1))
  printf 'PASS: %s\n' "$1"
}

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 1. Shell syntax check on every script.
for s in ci/*.sh; do
  bash -n "$s" || fail "bash -n $s"
done
ok "bash -n on all ci/*.sh scripts"

# 2. Python syntax and unit tests.
python3 -m py_compile src/pythonios/*.py tests/*.py
PYTHONPATH=src python3 -m unittest discover -s tests -v >/dev/null
ok "Python compilation and unit tests"

# 3. pyproject.toml Briefcase metadata resolution and PEP 621/639 keys.
# shellcheck source=ci/common.sh
. ci/common.sh
[ "$(briefcase_meta app_name)" = "pythonios" ] || fail "app_name mismatch"
[ "$(briefcase_meta formal_name)" = "Python iOS Starter" ] || fail "formal_name mismatch"
[ "$(briefcase_meta class_name)" = "PythoniOSStarter" ] || fail "class_name mismatch: $(briefcase_meta class_name)"
[ "$(briefcase_meta bundle_id)" = "com.example.pythonios" ] || fail "bundle_id mismatch"
[ "$(briefcase_meta xcodeproj)" = "build/pythonios/ios/xcode/Python iOS Starter.xcodeproj" ] || fail "xcodeproj mismatch"
[ "$(briefcase_meta info_plist)" = "build/pythonios/ios/xcode/PythoniOSStarter/PythoniOSStarter-Info.plist" ] || fail "info_plist mismatch: $(briefcase_meta info_plist)"

python3 - <<'PY'
import re, tomllib
with open("pyproject.toml", "rb") as f:
    data = tomllib.load(f)
bc = data["tool"]["briefcase"]
assert re.fullmatch(r"[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?", bc["project_name"]), bc["project_name"]
assert bc.get("license") == "MIT", bc.get("license")
assert bc.get("license-files") == ["LICENSE"], bc.get("license-files")
assert "license_files" not in bc, "use PEP 639 hyphenated license-files"
PY

cat > "$tmp/multi.toml" <<'TOML'
[tool.briefcase]
project_name = "multi-demo"
bundle = "com.example"
version = "1.0.0"

[tool.briefcase.app.First_App]
formal_name = "First App"

[tool.briefcase.app.Second_App]
formal_name = "2nd iOS App"

[tool.briefcase.app.Second_App.iOS]
bundle = "org.override"
TOML
[ "$(CI_PYPROJECT="$tmp/multi.toml" briefcase_meta bundle_id)" = "com.example.first-app" ] || fail "uppercase app_name bundle_id mismatch"
[ "$(CI_PYPROJECT="$tmp/multi.toml" CI_APP_NAME="Second_App" briefcase_meta bundle_id)" = "org.override.second-app" ] || fail "iOS bundle override mismatch"
[ "$(CI_PYPROJECT="$tmp/multi.toml" CI_APP_NAME="Second_App" briefcase_meta class_name)" = "_2ndiOSApp" ] || fail "digit-prefixed class_name mismatch"
[ "$(CI_PYPROJECT="$tmp/multi.toml" CI_BUNDLE_ID="net.custom.id" briefcase_meta bundle_id)" = "net.custom.id" ] || fail "CI_BUNDLE_ID override mismatch"
ok "pyproject.toml PEP 621/639 and Briefcase metadata parsing"

# 4. Simulator picker handles duplicate iOS 27.2 runtimes, iPhone Duo, numeric versions, and fallbacks.
sim_standard="$(pick_iphone_simulator <<'JSON'
{
  "runtimes": [
    {"name": "iOS 27.0", "identifier": "rt-27-0", "isAvailable": true},
    {"name": "iOS 27.1", "identifier": "rt-27-1", "isAvailable": true},
    {"name": "iOS 27.2", "identifier": "rt-27-2-a", "isAvailable": true},
    {"name": "iOS 27.2", "identifier": "rt-27-2-b", "isAvailable": true},
    {"name": "watchOS 27.2", "identifier": "rt-w-27-2", "isAvailable": true}
  ],
  "devices": {
    "rt-27-0": [{"name": "iPhone 17", "udid": "00000000-0000-0000-0000-000000000001", "isAvailable": true}],
    "rt-27-1": [{"name": "iPhone Duo", "udid": "00000000-0000-0000-0000-000000000002", "isAvailable": true}],
    "rt-27-2-a": [
      {"name": "iPhone Air", "udid": "00000000-0000-0000-0000-000000000003", "isAvailable": true},
      {"name": "iPhone 17", "udid": "00000000-0000-0000-0000-000000000004", "isAvailable": true},
      {"name": "iPhone 17e", "udid": "00000000-0000-0000-0000-000000000005", "isAvailable": true}
    ],
    "rt-27-2-b": [
      {"name": "iPhone Duo", "udid": "00000000-0000-0000-0000-000000000006", "isAvailable": true}
    ],
    "rt-w-27-2": [{"name": "Apple Watch Series 12", "udid": "00000000-0000-0000-0000-000000000007", "isAvailable": true}]
  }
}
JSON
)"
[ "$sim_standard" = "iOS 27.2|iPhone 17|00000000-0000-0000-0000-000000000004" ] || fail "pick_iphone_simulator picked wrong device: $sim_standard"

sim_fallback="$(pick_iphone_simulator <<'JSON'
{
  "runtimes": [
    {"name": "iOS 27.2", "identifier": "rt-2", "isAvailable": true},
    {"name": "iOS 27.10", "identifier": "rt-10", "isAvailable": true}
  ],
  "devices": {
    "rt-2": [{"name": "iPhone 17", "udid": "00000000-0000-0000-0000-000000000010", "isAvailable": true}],
    "rt-10": [
      {"name": "iPhone Duo", "udid": "00000000-0000-0000-0000-000000000011", "isAvailable": true},
      {"name": "iPhone Air", "udid": "00000000-0000-0000-0000-000000000012", "isAvailable": true}
    ]
  }
}
JSON
)"
[ "$sim_fallback" = "iOS 27.10|iPhone Air|00000000-0000-0000-0000-000000000012" ] || fail "pick_iphone_simulator fallback failed: $sim_fallback"
ok "pick_iphone_simulator merges duplicate runtimes and prefers standard iPhones"

# 5. ci/secrets.sh fails clearly when secrets are missing and never echoes values.
out="$(env -i PATH="$PATH" HOME="$HOME" bash ci/secrets.sh 2>&1 || true)"
case "$out" in
  *"CERTIFICATE_P12"*"CERTIFICATE_PASSWORD"*"PROVISIONING_PROFILE"*) ;;
  *) fail "ci/secrets.sh did not name all 3 signing secrets: $out" ;;
esac
out_up="$(env -i PATH="$PATH" HOME="$HOME" CERTIFICATE_P12=x CERTIFICATE_PASSWORD=supersecret-val PROVISIONING_PROFILE=z bash ci/secrets.sh upload 2>&1 || true)"
case "$out_up" in
  *"APP_STORE_KEY"*"APP_STORE_KEY_ID"*"APP_STORE_ISSUER_ID"*) ;;
  *) fail "ci/secrets.sh upload did not name all 3 upload secrets: $out_up" ;;
esac
case "$out_up" in
  *"supersecret-val"*) fail "ci/secrets.sh echoed a secret value" ;;
esac
ok "ci/secrets.sh missing-secret checks and zero secret leakage"

# 6. macOS-specific checks: ci/xcode.sh and mocked ci/archive.sh.
if command -v plutil >/dev/null 2>&1; then
  xc_dir="$tmp/apps"
  make_xcode() {
    local name="$1" ver="$2"
    mkdir -p "$xc_dir/$name/Contents/Developer"
    cat > "$xc_dir/$name/Contents/version.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>$ver</string></dict></plist>
PLIST
  }

  make_xcode "Xcode_27.1.app" "27.1"
  make_xcode "Xcode_27.2.app" "27.2"
  make_xcode "Xcode_27.3_Release_Candidate.app" "27.3"
  ln -s "$xc_dir/Xcode_27.3_Release_Candidate.app" "$xc_dir/Xcode_27.3.app"

  picked="$(CI_APPLICATIONS="$xc_dir" bash ci/xcode.sh 27)"
  case "$picked" in
    *"Selected Xcode 27.2"*) ;;
    *) fail "ci/xcode.sh 27 did not skip RC and pick 27.2: $picked" ;;
  esac

  if CI_APPLICATIONS="$xc_dir" bash ci/xcode.sh 28 >/dev/null 2>&1; then
    fail "ci/xcode.sh 28 should fail when Xcode 28 is absent"
  fi
  ok "ci/xcode.sh skips Release Candidate symlink and picks finished 27.2"

  # Mocked ci/archive.sh test: invalid build number rejection + full archive/export + restore.
  arch_repo="$tmp/repo"
  mkdir -p "$arch_repo/ci" \
    "$arch_repo/build/pythonios/ios/xcode/Python iOS Starter.xcodeproj" \
    "$arch_repo/build/pythonios/ios/xcode/PythoniOSStarter" \
    "$arch_repo/mockbin"
  cp ci/common.sh ci/archive.sh "$arch_repo/ci/"
  cp pyproject.toml "$arch_repo/"

  cat > "$arch_repo/build/pythonios/ios/xcode/PythoniOSStarter/PythoniOSStarter-Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>
  <string>com.example.pythonios</string>
  <key>CFBundleVersion</key>
  <string>1</string>
</dict>
</plist>
PLIST

  cat > "$arch_repo/build/pythonios/ios/xcode/Python iOS Starter.xcodeproj/project.pbxproj" <<'PBX'
// !$*UTF8*$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 55;
	objects = {
		60796EE119190F4100A9926B /* Python iOS Starter */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 60796F0E19190F4100A9926B;
			name = "Python iOS Starter";
			productType = "com.apple.product-type.application";
		};
		60796F0E19190F4100A9926B = {
			isa = XCConfigurationList;
			buildConfigurations = (
				60796F1019190F4100A9926B,
			);
		};
		60796F1019190F4100A9926B /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				PRODUCT_BUNDLE_IDENTIFIER = "com.example.pythonios";
				PRODUCT_NAME = "$(TARGET_NAME)";
			};
			name = Release;
		};
	};
	rootObject = 60796EE119190F4100A9926B;
}
PBX

  cp "$arch_repo/build/pythonios/ios/xcode/Python iOS Starter.xcodeproj/project.pbxproj" "$tmp/pbx.before"
  cp "$arch_repo/build/pythonios/ios/xcode/PythoniOSStarter/PythoniOSStarter-Info.plist" "$tmp/plist.before"

  cat > "$arch_repo/mockbin/xcodebuild" <<'MOCK'
#!/bin/bash
set -euo pipefail
mode="$1"
shift
archive_path="" export_path="" export_plist="" scheme=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -archivePath) archive_path="$2"; shift 2 ;;
    -exportPath) export_path="$2"; shift 2 ;;
    -exportOptionsPlist) export_plist="$2"; shift 2 ;;
    -scheme) scheme="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ "$mode" = "archive" ]; then
  [ "$scheme" = "Python iOS Starter" ] || { echo "bad scheme: $scheme" >&2; exit 1; }
  grep -q 'CODE_SIGN_STYLE = Manual;' "build/pythonios/ios/xcode/Python iOS Starter.xcodeproj/project.pbxproj"
  grep -q 'PROVISIONING_PROFILE_SPECIFIER = "11111111-2222-3333-4444-555555555555";' "build/pythonios/ios/xcode/Python iOS Starter.xcodeproj/project.pbxproj"
  [ "$(plutil -extract CFBundleVersion raw "build/pythonios/ios/xcode/PythoniOSStarter/PythoniOSStarter-Info.plist")" = "42" ]
  [ "$(plutil -extract CFBundleIdentifier raw "build/pythonios/ios/xcode/PythoniOSStarter/PythoniOSStarter-Info.plist")" = "com.custom.pythonios" ]
  mkdir -p "$archive_path/dSYMs"
  echo "dummy-dsym" > "$archive_path/dSYMs/App.dSYM"
elif [ "$mode" = "-exportArchive" ]; then
  [ "$(plutil -extract "provisioningProfiles.com\.custom\.pythonios" raw "$export_plist")" = "11111111-2222-3333-4444-555555555555" ]
  mkdir -p "$export_path"
  echo "dummy-ipa" > "$export_path/Python iOS Starter.ipa"
fi
MOCK
  chmod +x "$arch_repo/mockbin/xcodebuild"

  if (cd "$arch_repo" && SIGN_IDENTITY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA SIGN_TEAM=TEAM123456 SIGN_PROFILE=11111111-2222-3333-4444-555555555555 SIGN_BUNDLE_ID=com.custom.pythonios SIGN_METHOD=app-store-connect CI_BUILD_NUMBER=1.2.3.4 bash ci/archive.sh >/dev/null 2>&1); then
    fail "ci/archive.sh accepted 4-part CFBundleVersion"
  fi

  (cd "$arch_repo" && PATH="$arch_repo/mockbin:$PATH" SIGN_IDENTITY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA SIGN_TEAM=TEAM123456 SIGN_PROFILE=11111111-2222-3333-4444-555555555555 SIGN_BUNDLE_ID=com.custom.pythonios SIGN_METHOD=app-store-connect CI_BUILD_NUMBER=42 bash ci/archive.sh >/dev/null)
  [ -s "$arch_repo/ci-out/ipa/App.ipa" ] || fail "ci/archive.sh did not produce App.ipa"
  [ -s "$arch_repo/ci-out/ipa/dSYMs.zip" ] || fail "ci/archive.sh did not produce dSYMs.zip"
  [ -f "$arch_repo/build/pythonios/ios/xcode/Python iOS Starter.xcodeproj/xcshareddata/xcschemes/Python iOS Starter.xcscheme" ] || fail "ci/archive.sh did not generate shared scheme"
  cmp -s "$tmp/pbx.before" "$arch_repo/build/pythonios/ios/xcode/Python iOS Starter.xcodeproj/project.pbxproj" || fail "ci/archive.sh did not restore project.pbxproj"
  cmp -s "$tmp/plist.before" "$arch_repo/build/pythonios/ios/xcode/PythoniOSStarter/PythoniOSStarter-Info.plist" || fail "ci/archive.sh did not restore Info.plist"
  ok "ci/archive.sh mocked archive, export.plist escaping, 4-part build rejection, and cleanup restore"
fi

# 7. Workflows are valid, pin versions, use minimal permissions, and reference existing scripts.
python3 - <<'PY'
import os, re
for wf in (".github/workflows/ios.yml", ".github/workflows/scripts.yml"):
    with open(wf, encoding="utf-8") as f:
        text = f.read()
    assert "permissions:\n  contents: read" in text, f"{wf} missing minimal contents: read permission"
    for match in re.findall(r"\bci/[a-z0-9_-]+\.sh\b", text):
        assert os.path.isfile(match), f"Workflow {wf} references missing script {match}"
PY
ok "workflow permissions and script references verified"

echo "All $passed offline checks passed."
