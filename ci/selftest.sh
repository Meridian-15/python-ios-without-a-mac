#!/bin/bash
# Fast offline checks for scripts, pyproject.toml parsing, unit tests, and Xcode version selection.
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

# 1. Shell syntax check on every script.
for s in ci/*.sh; do
  bash -n "$s" || fail "bash -n $s"
done
ok "bash -n on all ci/*.sh scripts"

# 2. Python syntax and unit tests.
python3 -m py_compile src/pythonios/*.py tests/*.py
PYTHONPATH=src python3 -m unittest discover -s tests -v >/dev/null
ok "Python compilation and unit tests"

# 3. pyproject.toml metadata resolution via ci/common.sh.
# shellcheck source=ci/common.sh
. ci/common.sh
[ "$(briefcase_meta app_name)" = "pythonios" ] || fail "app_name mismatch"
[ "$(briefcase_meta formal_name)" = "Python iOS Starter" ] || fail "formal_name mismatch"
[ "$(briefcase_meta class_name)" = "PythonIosStarter" ] || fail "class_name mismatch"
[ "$(briefcase_meta bundle_id)" = "com.example.pythonios" ] || fail "bundle_id mismatch"
[ "$(briefcase_meta xcodeproj)" = "build/pythonios/ios/xcode/Python iOS Starter.xcodeproj" ] || fail "xcodeproj mismatch"
ok "pyproject.toml Briefcase metadata parsing"

# 4. ci/secrets.sh fails clearly when secrets are missing.
out="$(env -i PATH="$PATH" HOME="$HOME" bash ci/secrets.sh 2>&1 || true)"
case "$out" in
  *"CERTIFICATE_P12"* ) ;;
  *) fail "ci/secrets.sh did not name CERTIFICATE_P12" ;;
esac
out_up="$(env -i PATH="$PATH" HOME="$HOME" bash ci/secrets.sh upload 2>&1 || true)"
case "$out_up" in
  *"APP_STORE_KEY"* ) ;;
  *) fail "ci/secrets.sh upload did not name APP_STORE_KEY" ;;
esac
ok "ci/secrets.sh missing-secret checks"

# 5. ci/xcode.sh version picker (skips Release Candidate and Beta, picks finished 27.2).
if command -v plutil >/dev/null 2>&1; then
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT

  make_xcode() {
    local name="$1" ver="$2"
    mkdir -p "$tmp/$name/Contents/Developer"
    cat > "$tmp/$name/Contents/version.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>$ver</string></dict></plist>
PLIST
  }

  make_xcode "Xcode_27.1.app" "27.1"
  make_xcode "Xcode_27.2.app" "27.2"
  make_xcode "Xcode_27.3_Release_Candidate.app" "27.3"
  ln -s "$tmp/Xcode_27.3_Release_Candidate.app" "$tmp/Xcode_27.3.app"

  picked="$(CI_APPLICATIONS="$tmp" bash ci/xcode.sh 27)"
  case "$picked" in
    *"Selected Xcode 27.2"*) ;;
    *) fail "ci/xcode.sh 27 did not skip RC and pick 27.2: $picked" ;;
  esac

  if CI_APPLICATIONS="$tmp" bash ci/xcode.sh 28 >/dev/null 2>&1; then
    fail "ci/xcode.sh 28 should fail when Xcode 28 is absent"
  fi
  ok "ci/xcode.sh skips Release Candidate symlink and picks finished 27.2"
fi

# 6. Workflows are readable and reference existing ci/ scripts.
python3 - <<'PY'
import os, re
for wf in (".github/workflows/ios.yml", ".github/workflows/scripts.yml"):
    with open(wf, encoding="utf-8") as f:
        text = f.read()
    for match in re.findall(r"\bci/[a-z0-9_-]+\.sh\b", text):
        assert os.path.isfile(match), f"Workflow {wf} references missing script {match}"
PY
ok "workflow script references exist"

echo "All $passed offline checks passed."
