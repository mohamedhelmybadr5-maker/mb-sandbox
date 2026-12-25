#!/usr/bin/env bash
# Prints what the built APK actually exposes. Run on the release APK before shipping.
set -u
APK="${1:-app/build/outputs/apk/release/app-release.apk}"
SDKMGR_DIR=$(ls -d /usr/local/lib/android/sdk/cmdline-tools/*/bin 2>/dev/null | head -1)
APKANALYZER="$SDKMGR_DIR/apkanalyzer"
echo "=== APK: $APK"
ls -l "$APK" || exit 1

echo
echo "=== exported components (manifest)"
"$APKANALYZER" manifest print "$APK" | grep -E '<(activity|receiver|service)|android:exported|android:permission' | sed 's/^[[:space:]]*//'

echo
echo "=== backup settings"
"$APKANALYZER" manifest print "$APK" | grep -E 'allowBackup|fullBackupContent|dataExtractionRules' || echo "(no backup attributes found)"

echo
echo "=== private keys: where do they live in the APK"
rm -rf /tmp/apkscan && mkdir -p /tmp/apkscan && unzip -o -q "$APK" -d /tmp/apkscan
echo "assets:"; ls /tmp/apkscan/assets 2>/dev/null || echo "(none)"
echo "files containing 'PrivateKey' outside assets:"
grep -rl "PrivateKey" /tmp/apkscan --exclude-dir=assets 2>/dev/null || echo "(none - good)"

echo
echo "=== exported components without a permission (should be only the launcher activity and the admin receiver)"
"$APKANALYZER" manifest print "$APK" | python3 - <<'PY'
import re, sys
xml = sys.stdin.read()
blocks = re.findall(r"<(activity|receiver|service)\b(.*?)(?:/>|>)", xml, re.S)
for kind, body in blocks:
    name = re.search(r'android:name="([^"]+)"', body)
    exported = re.search(r'android:exported="(true|false)"', body)
    perm = re.search(r'android:permission="([^"]+)"', body)
    if exported and exported.group(1) == "true" and not perm:
        print(f"  {kind} {name.group(1) if name else '?'}: exported, no permission")
PY
echo
echo "=== done"
