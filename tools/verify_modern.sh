#!/usr/bin/env bash
# Modern-Android check: does the app's own provisioning button create the work profile on a
# Google APIs image with Play services? Then does freeze and remove still work inside it?
set -x
OUT=${OUTDIR:-evidence3}
mkdir -p "$OUT"

dump() { adb shell uiautomator dump /sdcard/$1.xml >/dev/null 2>&1; adb pull /sdcard/$1.xml /tmp/$1.xml >/dev/null 2>&1; cp /tmp/$1.xml "$OUT"/$1.xml 2>/dev/null; }
tap() { python3 tools/tap.py "$1" --file /tmp/$2.xml "${@:3}"; }

echo "=== android version"; adb shell getprop ro.build.version.release; adb shell getprop ro.build.version.sdk
echo "=== play services present?"; adb shell pm list packages | grep -c "com.google.android.gms" || true

adb install -r app/build/outputs/apk/debug/app-debug.apk
adb install -r guest/build/outputs/apk/debug/guest-debug.apk
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 8

echo "=== navigate to the app's settings screen"
for i in 1 2 3 4 5 6; do
  dump m1
  if grep -q "التطبيق مقفول" /tmp/m1.xml 2>/dev/null; then
    adb shell input tap 160 300; sleep 1; adb shell input text 1234; sleep 2
    dump m1; tap "فتح" m1 || true; sleep 4; continue
  fi
  if grep -q "البيئة المعزولة" /tmp/m1.xml 2>/dev/null; then echo "settings open"; break; fi
  if grep -q "الإعدادات" /tmp/m1.xml 2>/dev/null; then tap "الإعدادات" m1 || true; sleep 5; continue; fi
  sleep 4
done
adb shell screencap -p /sdcard/m1.png && adb pull /sdcard/m1.png "$OUT"/m1.png

echo "=== press the app's own setup button"
python3 tools/tap.py "تفعيل البيئة" --file /tmp/m1.xml || python3 tools/tap.py "البيئة" --contains --file /tmp/m1.xml || true
sleep 10
dump m2
adb shell screencap -p /sdcard/m2.png && adb pull /sdcard/m2.png "$OUT"/m2.png
echo "=== provisioning failure log (captured immediately)"
adb logcat -d -b all -s ManagedProvisioning:V DevicePolicyManager:V > "$OUT"/provision.log || true
grep -i -E " E | W |Neither|fail|cannot" "$OUT"/provision.log | tail -25 || true
cat "$OUT"/provision.log

echo "=== device-admin prompt"
for i in 1 2 3 4 5 6; do
  if python3 tools/tap.py "Activate this device admin app" --file /tmp/m2.xml; then echo "admin prompt accepted"; break; fi
  if python3 tools/tap.py "Activate" --contains --file /tmp/m2.xml; then echo "admin prompt accepted (contains)"; break; fi
  if python3 tools/tap.py "تنشيط" --contains --file /tmp/m2.xml; then echo "admin prompt accepted (ar)"; break; fi
  sleep 3
  dump m2
done
sleep 10
dump m3
adb shell screencap -p /sdcard/m3.png && adb pull /sdcard/m3.png "$OUT"/m3.png

echo "=== provisioning confirmation"
for i in 1 2 3 4 5 6 7 8 9 10; do
  if python3 tools/tap.py "Accept" --contains --file /tmp/m3.xml; then echo "confirmation: Accept"; break; fi
  if python3 tools/tap.py "قبول" --contains --file /tmp/m3.xml; then echo "confirmation: قبول"; break; fi
  if python3 tools/tap.py "موافق" --contains --file /tmp/m3.xml; then echo "confirmation: موافق"; break; fi
  if python3 tools/tap.py "Set up" --contains --file /tmp/m3.xml; then echo "confirmation: Set up"; break; fi
  if python3 tools/tap.py "Continue" --contains --file /tmp/m3.xml; then echo "confirmation: Continue"; break; fi
  if python3 tools/tap.py "متابعة" --contains --file /tmp/m3.xml; then echo "confirmation: متابعة"; break; fi
  if python3 tools/tap.py "إنشاء" --contains --file /tmp/m3.xml; then echo "confirmation: إنشاء"; break; fi
  if python3 tools/tap.py "التالي" --contains --file /tmp/m3.xml; then echo "confirmation: التالي"; break; fi
  sleep 4
  dump m3
done
adb shell screencap -p /sdcard/m4.png && adb pull /sdcard/m4.png "$OUT"/m4.png

echo "=== wait for the profile"
NEWUSER=""
for i in $(seq 1 40); do
  NEWUSER=$(adb shell pm list users | tr -d '\r' | grep -o "UserInfo{[0-9]*" | tr -dc '0-9\n' | grep -v '^0$' | head -1)
  if [ -n "$NEWUSER" ]; then echo "profile user $NEWUSER up after $i polls"; break; fi
  sleep 5
done
adb shell pm list users | tr -d '\r'
echo "NEWUSER=${NEWUSER:-none}"
echo "=== device policy"
adb shell dumpsys device_policy | grep -i -A10 "Profile Owner" | head -30
adb logcat -d | grep -i -E "ManagedProvisioning|profile owner|PROVISION" | tail -15 || true
adb shell screencap -p /sdcard/m5.png && adb pull /sdcard/m5.png "$OUT"/m5.png
adb logcat -d > "$OUT"/logcat.txt || true
adb shell dumpsys device_policy > "$OUT"/device_policy.txt || true

if [ -z "$NEWUSER" ]; then echo "PROVISION_MODERN=none"; exit 0; fi
echo "PROVISION_MODERN=user $NEWUSER"

echo "=== install the manager inside the profile, freeze one app, remove the guest"
adb install --user "$NEWUSER" -r app/build/outputs/apk/debug/app-debug.apk || true
adb install --user "$NEWUSER" -r guest/build/outputs/apk/debug/guest-debug.apk || true
sleep 4
adb shell am start --user "$NEWUSER" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 8
dump m6
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/m6.xml | head -1
LABEL=$(grep -o 'text="[^"]*"' /tmp/m6.xml | sed 's/text="//; s/"$//' | grep -v -E "الإعدادات|تطبيق جوه البيئة|MB Sandbox|^$" | head -1)
echo "freeze target: $LABEL"
tap "$LABEL" m6 --long
sleep 3
dump m7
tap "تجميد" m7
sleep 5
dump m8
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/m8.xml | head -1
adb shell screencap -p /sdcard/m8.png && adb pull /sdcard/m8.png "$OUT"/m8.png

echo "=== remove the guest app from inside the profile"
for i in 1 2 3 4 5 6; do
  dump m9
  if grep -q 'text="تطبيق تجريبي"' /tmp/m9.xml; then break; fi
  adb shell input swipe 180 560 180 240 250 || true
  sleep 2
done
python3 tools/tap.py "تطبيق تجريبي" --long --file /tmp/m9.xml || true
sleep 3
dump m10
python3 tools/tap.py "إزالة من البيئة" --file /tmp/m10.xml || true
sleep 3
dump m11
python3 tools/tap.py "إزالة" --file /tmp/m11.xml || true
sleep 5
for i in 1 2 3 4 5; do
  dump m12
  if grep -q 'text="OK"' /tmp/m12.xml; then python3 tools/tap.py "OK" --file /tmp/m12.xml || true; echo "uninstaller accepted"; break; fi
  if grep -q 'text="موافق"' /tmp/m12.xml; then python3 tools/tap.py "موافق" --file /tmp/m12.xml || true; echo "uninstaller accepted (ar)"; break; fi
  if grep -q 'text="إزالة"' /tmp/m12.xml; then python3 tools/tap.py "إزالة" --file /tmp/m12.xml || true; echo "uninstaller accepted (ar remove)"; break; fi
  sleep 3
done
sleep 8
echo "guest in profile?"; adb shell pm list packages --user "$NEWUSER" | grep -i guest || echo "GUEST GONE from profile"
adb shell screencap -p /sdcard/m13.png && adb pull /sdcard/m13.png "$OUT"/m13.png
echo "MODERN_SCRIPT_DONE"
