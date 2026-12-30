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
# Prints one requested field: app_name | formal_name | class_name | bundle_id | bundle_dir | xcodeproj | pbxproj | info_plist
briefcase_meta() {
  local field="$1"
  local toml="${CI_PYPROJECT:-pyproject.toml}"
  if [ ! -f "$toml" ]; then
    return 1
  fi
  python3 - "$toml" "$field" "${CI_APP_NAME:-}" "${CI_BUNDLE_ID:-}" <<'PY'
import keyword, os, sys, tomllib, unicodedata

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
ios = app.get("iOS", {}) if isinstance(app.get("iOS"), dict) else {}
xcode = ios.get("xcode", {}) if isinstance(ios.get("xcode"), dict) else {}

def merged(key, default=""):
    for layer in (xcode, ios, app, bc):
        if key in layer and layer[key] not in (None, ""):
            return layer[key]
    return default

def make_class_name(formal_name):
    # Matches briefcase.config.make_class_name() in Briefcase 0.4.8.
    xid_start = {"Lu", "Ll", "Lt", "Lm", "Lo", "Nl"}
    xid_continue = xid_start | {"Mn", "Mc", "Nd", "Pc"}
    class_name = "".join(
        ch
        for ch in unicodedata.normalize("NFKC", formal_name)
        if unicodedata.category(ch) in xid_continue or ch == "_"
    )
    if (
        class_name
        and unicodedata.category(class_name[0]) not in xid_start
        and class_name[0] != "_"
    ):
        class_name = f"_{class_name}"
    if keyword.iskeyword(class_name):
        class_name = f"_{class_name}"
    return class_name

formal_name = merged("formal_name", app_name)
bundle = merged("bundle", "")
class_name = make_class_name(formal_name)
bundle_name = app_name.replace("_", "-").lower()
bundle_id = override_bundle_id or (f"{bundle}.{bundle_name}" if bundle else "")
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

# Reads `xcrun simctl list -j` JSON from stdin and prints `runtime|device_name|udid`
# for a single-screen iPhone under the newest available iOS simulator runtime.
pick_iphone_simulator() {
  python3 -c '
import json, re, sys

data = json.load(sys.stdin)
runtimes = data.get("runtimes", [])
devices_by_key = data.get("devices", {})

by_version = {}
for rt in runtimes:
    name = rt.get("name", "")
    if not rt.get("isAvailable") or not name.startswith("iOS "):
        continue
    ver_str = name.split(" ", 1)[1].strip()
    try:
        ver_tuple = tuple(int(part) for part in ver_str.split("."))
    except ValueError:
        continue
    ident = rt.get("identifier", "")
    raw_devices = devices_by_key.get(ident)
    if raw_devices is None:
        raw_devices = devices_by_key.get(name, [])
    for dev in raw_devices:
        if dev.get("isAvailable") and dev.get("name", "").startswith("iPhone"):
            by_version.setdefault((ver_tuple, name), []).append(
                (dev["name"], dev["udid"])
            )

if not by_version:
    sys.exit(1)

best_key = max(by_version, key=lambda item: item[0])
runtime_name = best_key[1]
candidates = sorted(by_version[best_key])

def rank(item):
    dev_name = item[0]
    is_duo = "duo" in dev_name.lower()
    is_numbered = bool(re.match(r"^iPhone [0-9]", dev_name))
    # Prefer standard single-screen numbered iPhones (for example iPhone 17, iPhone 17e)
    # over foldable iPhone Duo or unnumbered models, while still falling back if needed.
    return (1 if is_duo else 0, 0 if is_numbered else 1, dev_name)

best_name, best_udid = min(candidates, key=rank)
sys.stdout.write(f"{runtime_name}|{best_name}|{best_udid}")
'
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
