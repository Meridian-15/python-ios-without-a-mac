# shellcheck shell=bash disable=SC2034
# Shared helpers for the BeeWare iOS CI scripts. Works with macOS bash 3.2 and Linux bash.

KEEP="${CI_KEEP:-${RUNNER_WORKSPACE:-$PWD/ci-out}/python-ios}"
TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
TEMP="${TEMP%/}"
RUN="${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-${GITHUB_JOB:-job}"
KEYCHAIN="$TEMP/ios-build-$RUN.keychain-db"
PROFILES="${CI_PROFILES:-$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles}"

stop() {
  local title="$1" text="$2"
  echo "::error title=$title::${text%%$'\n'*}"
  printf '\n%s\n\n%s\n' "$title" "$text" >&2
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    printf '### %s\n\n%s\n' "$title" "$text" >> "$GITHUB_STEP_SUMMARY"
  fi
  exit 1
}

tell() {
  if [ -n "${GITHUB_ENV:-}" ]; then
    echo "$1=$2" >> "$GITHUB_ENV"
  else
    echo "$1=$2"
  fi
}

# Reads Briefcase app metadata from pyproject.toml using Python 3.11+ stdlib tomllib.
# Prints one requested field: app_name | formal_name | bundle_id | bundle_dir | xcodeproj | pbxproj | info_plist
briefcase_meta() {
  local field="$1"
  local toml="${CI_PYPROJECT:-pyproject.toml}"
  if [ ! -f "$toml" ]; then
    return 1
  fi
  python3 - "$toml" "$field" "${CI_APP_NAME:-}" "${CI_BUNDLE_ID:-}" <<'PY'
import os, re, sys, tomllib

toml_path, field, wanted_app, override_bundle_id = sys.argv[1:5]
with open(toml_path, "rb") as f:
    data = tomllib.load(f)

bc = data.get("tool", {}).get("briefcase", {})
apps = bc.get("app", {})
if not apps:
    sys.exit(1)

if wanted_app:
    if wanted_app not in apps:
        sys.exit(1)
    app_name = wanted_app
else:
    app_name = bc.get("default_app") or next(iter(apps))
    if app_name not in apps:
        app_name = next(iter(apps))

app = apps[app_name]
formal_name = app.get("formal_name") or app_name
bundle = app.get("bundle") or bc.get("bundle") or ""
class_name = re.sub(r"[ \-!.,]", "", formal_name.title())
bundle_id = override_bundle_id or (
    f"{bundle}.{app_name.replace('_', '-')}" if bundle else ""
)
bundle_dir = os.path.join("build", app_name, "ios", "xcode")
xcodeproj = os.path.join(bundle_dir, f"{formal_name}.xcodeproj")
pbxproj = os.path.join(xcodeproj, "project.pbxproj")
info_plist = os.path.join(bundle_dir, class_name, f"{class_name}-Info.plist")

values = {
    "app_name": app_name,
    "formal_name": formal_name,
    "class_name": class_name,
    "bundle_id": bundle_id,
    "bundle_dir": bundle_dir,
    "xcodeproj": xcodeproj,
    "pbxproj": pbxproj,
    "info_plist": info_plist,
}
val = values.get(field, "")
if not val:
    sys.exit(1)
sys.stdout.write(val)
PY
}

# Finds a single .app bundle inside a directory (handles spaces in formal_name).
find_app_bundle() {
  local dir="$1" preferred="${2:-}" found='' count=0 candidate=''
  if [ -n "$preferred" ] && [ -d "$dir/$preferred.app" ]; then
    printf '%s' "$dir/$preferred.app"
    return 0
  fi
  if [ ! -d "$dir" ]; then
    return 1
  fi
  while IFS= read -r candidate; do
    [ -n "$candidate" ] || continue
    found="$candidate"
    count=$((count + 1))
  done < <(find "$dir" -maxdepth 1 -mindepth 1 -type d -name '*.app' | sort)
  if [ "$count" -eq 1 ]; then
    printf '%s' "$found"
    return 0
  fi
  return 1
}

listed_keychains() {
  security list-keychains -d user | sed -e 's/^[[:space:]]*"//' -e 's/"[[:space:]]*$//'
}

LIST_LOCK="${TMPDIR:-/tmp}/ios-build-list.lock"
LIST_LOCKED=0
lock_list() {
  local tries=0
  until mkdir "$LIST_LOCK" 2>/dev/null || [ "$tries" -ge 100 ]; do
    tries=$((tries + 1))
    sleep 0.1
  done
  if [ "$tries" -lt 100 ]; then
    LIST_LOCKED=1
  fi
}
unlock_list() {
  if [ "${LIST_LOCKED:-0}" = 1 ]; then
    rmdir "$LIST_LOCK" 2>/dev/null || true
    LIST_LOCKED=0
  fi
}
