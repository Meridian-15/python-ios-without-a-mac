# How do I build and package a Python Kivy or BeeWare iOS app from Windows without owning a Mac?

Write your Python app on Windows with BeeWare Briefcase and let GitHub Actions' macOS runner build it, boot an iPhone simulator, and save a screenshot for free in a public repository with no Apple account. Add Apple Developer signing secrets when you want a signed `.ipa` for TestFlight; Kivy's `kivy-ios` still pins its embedded iOS Python recipe to 3.11.6, so this template uses BeeWare Briefcase and Toga on Python 3.13.

<img src="docs/simulator.png" width="230" alt="This template's BeeWare Toga app in the iPhone simulator, on a Mac mini M6">

That's this repository's app on December 30, 2026, in the iPhone simulator of our own Mac mini M6. GitHub built it too: [its first green run](https://github.com/Meridian-15/python-ios-without-a-mac/actions/runs/52646925828) took 9 minutes on GitHub's Mac, with a simulator picture and the unsigned iPhone build.

We're [Roomier](https://roomier.dev), and we rent out Macs. If you need to tap through your app instead of reading CI screenshots, you can run it in the iPhone simulator of a rented Mac mini M6, with its desktop in your browser on Windows. Xcode 27.3 and the iPhone simulator are on it, and nobody asks for your ID. It's [US$15 a day](https://roomier.dev/mac/order?for=day&from=github), US$59 a week or US$139 a month. [What it's good for](#when-you-want-to-tap-the-app-yourself-and-look-for-a-fault)

## Three steps from Windows

1. **Create your repository from this template.** Click **Use this template** on GitHub, pick **Public** so GitHub's standard macOS runners are free, and clone it on Windows.
2. **Edit and run locally on Windows.** Change `src/pythonios/app.py`, run the unit tests, or preview the Toga desktop window in PowerShell before pushing (replace `py -3.13` with `python` if you installed Python without the `py` launcher):

```powershell
py -3.13 -m venv .venv
.\.venv\Scripts\python.exe -m pip install briefcase==0.4.8
$env:PYTHONPATH="src"; .\.venv\Scripts\python.exe -m unittest discover -s tests -v
.\.venv\Scripts\python.exe -m briefcase dev
```

3. **Push to `main` and download the artifacts.** Commit your changes and push. Open the **Actions** tab on GitHub and download `ios-simulator-screenshot` (`simulator.png`) and `ios-unsigned-app` (`pythonios-unsigned.app.zip`). No Apple account is required for either artifact.

### Adding this workflow to an existing BeeWare Briefcase project

Copy `.github/workflows/ios.yml` and `ci/` into your repository root, confirm `[tool.briefcase.app.<name>.iOS]` lists `toga-iOS==0.6.0` (or your iOS UI dependencies) in `pyproject.toml`, and mark the scripts executable from Windows PowerShell or Git Bash before committing:

```sh
git add --chmod=+x ci/*.sh
```

The scripts read your app name, formal name, and bundle ID directly from `pyproject.toml` (set `CI_APP_NAME` in the workflow `env` if your project defines multiple apps).

## What comes out

Every push to `main` and every pull request runs the `build` job on GitHub's `xcode-27` Apple silicon runner with no Apple account. Manual runs with **Sign** checked and `v*` tags also run `secrets` and `ship`.

| Job | Runner | Needs Apple account? | Artifact | What it proves |
| --- | --- | --- | --- | --- |
| `build` | `xcode-27` | No | `ios-simulator-screenshot` (`simulator.png`) | `briefcase create iOS` downloaded `Python.xcframework` and iOS wheels, `briefcase build iOS` compiled the simulator `.app`, and the Toga UI launched on an iPhone simulator. |
| `build` | `xcode-27` | No | `ios-unsigned-app` (`pythonios-unsigned.app.zip`) | Release `iphoneos` (`arm64`) compilation and Python framework embedding succeeded. Cannot be installed on a standard iPhone until signed. |
| `secrets` | `ubuntu-slim` | Checks secrets first | None | Fails in seconds with the exact missing secret names before booking a macOS runner. |
| `ship` | `xcode-27` | Yes (US$99/year) | `ios-signed-ipa` (`App.ipa`, `dSYMs.zip`) + optional TestFlight upload | Signed Release `.ipa` archived directly from Briefcase's generated `.xcodeproj` and ready for TestFlight. |

## Why BeeWare (Briefcase) instead of Kivy (`kivy-ios`) for Python 3.13+

Both projects produce an Xcode project that must compile on macOS, so neither can compile an iOS binary directly on Windows. Today (checked December 30, 2026), their Python and Apple silicon readiness differs sharply:

- **BeeWare Briefcase `0.4.8` + Toga `0.6.0`:** Downloads pre-compiled PEP 730 `Python.xcframework` support packages ([Python-Apple-support](https://github.com/beeware/Python-Apple-support/releases)) for Python 3.11 through 3.16, installs both `iphoneos` and `iphonesimulator` wheels, ships `UIApplicationSceneManifest` in [`briefcase-iOS-Xcode-template`](https://github.com/beeware/briefcase-iOS-Xcode-template), and fixed iOS 27 `UIScene` launch crashes in Toga `0.6.0` ([beeware/toga#4695](https://github.com/beeware/toga/issues/4695)).
- **Kivy `kivy-ios`:** Latest PyPI release is [`2025.5.17`](https://pypi.org/project/kivy-ios/) (May 18, 2025). Its embedded [`python3` recipe](https://github.com/kivy/kivy-ios/blob/master/kivy_ios/recipes/python3/__init__.py) is still pinned to **Python 3.11.6** (`libpython3.11.a`), and the pull request to upgrade to Python 3.12 ([kivy/kivy-ios#941](https://github.com/kivy/kivy-ios/pull/941)) remains open. Because `kivy-ios` does not build with Python 3.13 or newer on iOS today, this template does not include a Kivy job.

## Signing and TestFlight from Windows (no Mac required)

When you want to install your app on a real iPhone through TestFlight, you need an [Apple Developer Program](https://developer.apple.com/programs/) membership (US$99 a year). Before creating secrets, change `bundle = "com.example"` in `pyproject.toml` to a reverse-domain ID you own (your Bundle ID becomes `<bundle>.<app_name>`).

Run these commands in Git Bash (included with [Git for Windows](https://gitforwindows.org/)) or WSL on Windows. The `gh secret set` commands use the [GitHub CLI](https://cli.github.com/); otherwise paste each value in **Settings -> Secrets and variables -> Actions**.

### 1. Distribution certificate (`CERTIFICATE_P12`, `CERTIFICATE_PASSWORD`)

Create a private key and Certificate Signing Request (`MSYS_NO_PATHCONV=1` stops Git Bash on Windows from rewriting `-subj`):

```sh
MSYS_NO_PATHCONV=1 openssl req -new -newkey rsa:2048 -nodes \
  -keyout app.key -out app.csr \
  -subj "/emailAddress=you@example.com/CN=Your Name/C=US"
```

Upload `app.csr` at [Apple Certificates](https://developer.apple.com/account/resources/certificates/add), choose **Apple Distribution**, download `distribution.cer`, and export a `.p12`:

```sh
openssl x509 -inform der -in distribution.cer -out distribution.pem
openssl pkcs12 -export -legacy -inkey app.key -in distribution.pem -out certificate.p12
base64 < certificate.p12 | gh secret set CERTIFICATE_P12
gh secret set CERTIFICATE_PASSWORD
```

Keep `-legacy` on OpenSSL 3 so macOS `security import` can open the `.p12` (omit `-legacy` on OpenSSL 1.1). Keep `app.key` out of git; Apple never stores a copy.

### 2. Provisioning profile (`PROVISIONING_PROFILE`)

Register `<bundle>.<app_name>` under [Identifiers](https://developer.apple.com/account/resources/identifiers/add/bundleId), create an **App Store Connect** profile under [Profiles](https://developer.apple.com/account/resources/profiles/add) using that ID and certificate, download `profile.mobileprovision`, and save it:

```sh
base64 < profile.mobileprovision | gh secret set PROVISIONING_PROFILE
```

### 3. App Store Connect API key (`APP_STORE_KEY`, `APP_STORE_KEY_ID`, `APP_STORE_ISSUER_ID`)

Create the app record in [App Store Connect](https://appstoreconnect.apple.com/apps), then create a key under **Users and Access ->** [Integrations -> App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api) with the **App Manager** role. Download the `.p8` file (Apple lets you download it once) and pass the raw `.p8` text (not base64):

```sh
gh secret set APP_STORE_KEY < AuthKey_XXXXXXXXXX.p8
gh secret set APP_STORE_KEY_ID
gh secret set APP_STORE_ISSUER_ID
```

Open **Actions -> iOS -> Run workflow**, check **Sign** (and **Upload** for TestFlight), or push a tag like `v0.1.0`.

## What goes wrong and why

| What fails | Why it happens and how this template handles it | Reference |
| --- | --- | --- |
| `briefcase package iOS` does not produce an `.ipa` | Briefcase intentionally raises `NoDistributionArtefact` on iOS and tells you to open Xcode. `ci/archive.sh` generates a shared `.xcscheme`, patches manual signing on the target's Release config, and runs `xcodebuild archive` and `-exportArchive` directly on Briefcase's generated `.xcodeproj`. | [Briefcase iOS Xcode docs](https://briefcase.readthedocs.io/en/stable/reference/platforms/iOS/xcode.html) |
| Third-party C extensions fail to install for iOS | Briefcase requires pre-built PEP 730 iOS wheels for both `iphoneos` and `iphonesimulator`. Pure Python wheels work out of the box; packages with C/Rust code need iOS wheels built with `cibuildwheel` or hosted in a `--find-links` folder. | [Briefcase iOS wheels](https://briefcase.readthedocs.io/en/stable/reference/platforms/iOS/xcode.html) |
| App Store rejects `.a` static libraries inside wheels | Packages like NumPy can include `.a` files that App Store validation forbids. `pyproject.toml` sets `cleanup_paths = ["*/app_packages.*/**/*.a"]` so Briefcase strips them automatically. | [Briefcase executable binary content](https://briefcase.readthedocs.io/en/stable/reference/platforms/iOS/xcode.html) |
| Unsigned Release `iphoneos` build fails inside `Process Python libraries` | CPython's `utils.sh` build phase runs `codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY"` on every bundled `.so`. Leaving `EXPANDED_CODE_SIGN_IDENTITY` empty fails the phase; `ci/build-unsigned.sh` passes `EXPANDED_CODE_SIGN_IDENTITY="-"` for ad-hoc signing with no Apple certificate. | [CPython iOS `utils.sh`](https://github.com/python/cpython/blob/main/Platforms/Apple/testbed/Python.xcframework/build/utils.sh) |
| App crashes on launch on iOS 27 (`UIScene`) | Older Toga versions (`< 0.6.0`) did not adopt iOS 27's required `UIScene` lifecycle. Pinning `toga-iOS==0.6.0` and `briefcase==0.4.8` supplies both the `UIApplicationSceneManifest` plist keys and scene delegate support. | [beeware/toga#4695](https://github.com/beeware/toga/issues/4695) |
| `Permission denied` on `ci/*.sh` after editing on Windows | Windows NTFS does not track POSIX executable bits. Stage new or copied scripts with `git add --chmod=+x ci/*.sh`. | Git index mode |
| `security import` rejects `.p12` with wrong password on macOS | OpenSSL 3 defaults to AES-256-CBC encryption that macOS Keychain rejects. Export with `openssl pkcs12 -export -legacy`. | [GitHub Xcode signing docs](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications) |
| Keychain locks mid-build during CI signing | New macOS keychains default to a 300-second lock timeout. `ci/sign-in.sh` sets a 6-hour timeout (`-t 21600`) and installs profiles in Xcode 16+'s `~/Library/Developer/Xcode/UserData/Provisioning Profiles`. | [GitHub Xcode signing docs](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications) |
| Xcode 27.3 Release Candidate vs finished Xcode 27.2 on `xcode-27` | As of December 30, 2026, GitHub's `xcode-27` image ships finished Xcode 27.2 (with iOS 27.2 simulators) alongside `Xcode_27.3_Release_Candidate.app` (without a listed iOS 27.3 simulator). `ci/xcode.sh 27` picks the newest finished Xcode 27, so it uses 27.2 today and switches to 27.3 automatically once GitHub promotes it from Release Candidate. | [GitHub `xcode-27` image](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) |

## What costs what

- **GitHub Actions (this template):** Free on standard macOS runners (`xcode-27`, `macos-26`) and `ubuntu-slim` in **public repositories** ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)). Larger runners are billed even in public repositories. In **private repositories**, standard macOS runners cost **US$0.062 per minute** (`ubuntu-slim` is US$0.002 per minute), rounded up to whole minutes ([runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)), drawing first from your monthly included compute allowance (US$12 on Free, about 193 macOS minutes; US$18 on Pro/Team; US$300 on Enterprise Cloud).
- **TestFlight and App Store distribution:** Requires membership in the [Apple Developer Program](https://developer.apple.com/programs/) at **US$99 a year**. You do not need this to run the simulator screenshot or unsigned device build jobs.
- **Other CI services:** [Codemagic](https://codemagic.io/pricing/) includes 250 free macOS M2 build minutes a month on personal accounts (pay-as-you-go US$0.095/min on M2 or US$0.114/min on M4 after that). [Apple Xcode Cloud](https://developer.apple.com/xcode-cloud/) includes 25 compute hours a month with the US$99/year Apple Developer Program membership, though its first workflow setup requires opening the project in Xcode once.

**This workflow on a Mac of your own:** it took 9 min 4 s on GitHub's standard Mac and 4 min 41 s on our Mac mini M6, three minutes of that waiting for a package server that didn't answer. After one changed line, it took 55 seconds there. One run each, without the wait for a Mac. [What was the same, and what wasn't](https://github.com/Meridian-15/ios-build-times/blob/main/whole-workflows/README.md). In a private repository, `npx -y roomier runner` connects a [rented M6](https://roomier.dev/mac/order?for=month&from=github), and `runs-on: roomier` sends the job there. In a public one, stay with GitHub's Macs: they're free. On another Mac without `sudo`, `actions/setup-python` stops at its installer: there, take Python from Homebrew.

## When you want to tap the app yourself and look for a fault

CI screenshots tell you whether the app launched, not whether a button responds, a scroll view clips, or a layout breaks on rotation. When you need an interactive iPhone simulator from Windows, you can rent a whole Mac mini M6 in Calgary from [Roomier](https://roomier.dev) (nobody else on it: 12 cores, 16 GB of memory, 245 GB of disk with 130 GB free, macOS 27, with Xcode 27.3, the iPhone simulator, Homebrew, Git, and Node.js preinstalled, and no ID check).

`npx -y roomier up` does not support BeeWare or Kivy. Instead, connect over SSH from Windows (`npx -y roomier ssh`, using Node.js 22 or newer), clone your repo, install Python 3.13 with Homebrew (macOS's built-in `/usr/bin/python3` is 3.9, and Briefcase 0.4.8 requires Python 3.11 or newer; Homebrew works without `sudo`), and launch the simulator:

```sh
brew install python@3.13
python3.13 -m venv .venv
source .venv/bin/activate
python -m pip install briefcase==0.4.8
briefcase create iOS --no-input
briefcase run iOS
```

We ran these steps there on December 30, 2026, over SSH from another Mac, with this template: 8 seconds for Python, 15 for Briefcase, 11 to create the Xcode project, 10 to build it, and 7 to build it again.

Then open the Mac's desktop in your browser on Windows to tap through your app in the iPhone simulator (on Xcode 27, Briefcase opens Apple's Device Hub; pass `-d` to `briefcase run iOS` if you want to pick a specific iPhone model) and inspect Xcode directly. You are a standard user by default (Xcode, the simulator, and Homebrew work without `sudo`; administrator rights are available if you say so when you order, at the same price, with less memory). It costs US$139 a month (leave on any day and [you only pay for the days you had it](https://roomier.dev/mac/order?for=month&from=github)), US$59 a week, or [US$15 a day](https://roomier.dev/mac/order?for=day&from=github) (day and week plans end on their own).

## Pinned versions and what was checked

Checked December 30, 2026:

- **BeeWare Briefcase `0.4.8`** ([PyPI](https://pypi.org/project/briefcase/0.4.8/), [GitHub](https://github.com/beeware/briefcase/releases/tag/v0.4.8)) and **Toga `0.6.0`** (`toga-iOS==0.6.0`, [PyPI](https://pypi.org/project/toga-iOS/0.6.0/), [GitHub](https://github.com/beeware/toga/releases/tag/v0.6.0))
- **Python `3.13`** (cached as `3.13.17` on `xcode-27`; [Python-Apple-support `3.13`](https://github.com/beeware/Python-Apple-support/releases))
- **GitHub runner `xcode-27`** (macOS 27.0.1, finished Xcode 27.2 + iOS 27.2 simulators, `Xcode_27.3_Release_Candidate.app`; [image README](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md))
- **GitHub Actions:** `actions/checkout@v7.0.1`, `actions/setup-python@v7.1.0`, `actions/upload-artifact@v7.0.2`

Verification status:

- **Checked offline (`ci/selftest.sh`):** `bash -n` on all 11 scripts, Python syntax compilation and `unittest` suite, `pyproject.toml` PEP 621/639 and Briefcase metadata resolution (including `class_name` and multi-app/platform overrides), simulator selection against duplicate `iOS 27.2` runtimes, missing-secret errors in `ci/secrets.sh`, `ci/xcode.sh 27` Release Candidate skipping, mocked `ci/archive.sh` `project.pbxproj`/`Info.plist` patching and restore, and workflow script references.
- **Ran on GitHub's `xcode-27`** ([December 30, 2026](https://github.com/Meridian-15/python-ios-without-a-mac/actions/runs/52646925828)): `briefcase create iOS`, `briefcase build iOS`, the iPhone simulator with its screenshot, and the unsigned Release `iphoneos` build.
- **Run on a Mac mini M6 (macOS 27.3.1, Xcode 27.3, standard user, December 30, 2026, outside GitHub Actions):** `briefcase create iOS`, `briefcase build iOS`, and the app open on an iPhone simulator with Python 3.13.18.
- **Not tried:** real code signing and TestFlight upload (`ship` job) require a paid Apple Developer Program account and have not been run against App Store Connect from this template.

---

Made by [Roomier](https://roomier.dev), Meridian 15 Ltd., Calgary, Canada. Questions or corrections: hello@roomier.dev.

[MIT License](LICENSE). Not affiliated with Apple, BeeWare, Kivy, or GitHub. Apple, Xcode, TestFlight, iPhone, and macOS are trademarks of Apple Inc. GitHub is a trademark of GitHub, Inc.
