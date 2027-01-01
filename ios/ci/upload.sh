#!/bin/bash
# Builds the app, signs it with Apple's cloud-managed certificate and uploads it.
# Full Xcode logs name the developer, and this repository's logs are public, so only errors are shown.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 -m venv "$work/venv"
"$work/venv/bin/pip" install --quiet 'pyjwt[crypto]==2.10.1'
python="$work/venv/bin/python"
"$python" ci/appstore.py key-file "$work/key.p8"
team=$(tr -d '[:space:]' <<< "$TEAM_ID")
auth=(-allowProvisioningUpdates -authenticationKeyPath "$work/key.p8"
      -authenticationKeyID "$(tr -d '[:space:]' <<< "$ASC_KEY_ID")"
      -authenticationKeyIssuerID "$(tr -d '[:space:]' <<< "$ASC_ISSUER_ID")")
build=$(date -u +%Y%m%d%H%M)

quiet() {
  local name=$1; shift
  if ! "$@" > "$work/$name.log" 2>&1; then
    grep -iE "error|not |unable|fail|permission" "$work/$name.log" \
      | sed -E 's/Apple (Distribution|Development): [^"]*/Apple certificate/g; s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/[email]/g' | sort -u | head -40
    echo "::error::$name failed"
    exit 1
  fi
}

which xcodegen > /dev/null || brew install --quiet xcodegen
xcodegen generate --quiet
# The archive is unsigned. The export step signs it, which needs no registered test devices.
quiet archive xcodebuild archive -project BUDIVE.xcodeproj -scheme BUDIVE -destination 'generic/platform=iOS' \
  -archivePath "$work/BUDIVE.xcarchive" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE" CURRENT_PROJECT_VERSION="$build" \
  DEVELOPMENT_TEAM="$team" CODE_SIGNING_ALLOWED=NO
/usr/libexec/PlistBuddy -c "Add :teamID string $team" ci/ExportOptions.plist
quiet upload xcodebuild -exportArchive -archivePath "$work/BUDIVE.xcarchive" -exportPath "$work/out" \
  -exportOptionsPlist ci/ExportOptions.plist "${auth[@]}"
echo "Uploaded build $build"
"$python" ci/appstore.py wait "$APP" "$build"
