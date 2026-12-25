#!/usr/bin/env bash
# Second pass: create the work profile through the app's own provisioning button (not adb dpm),
# then prove the admin is really ours by freezing one app and wiping the profile.
set -x
mkdir -p evidence2

dump() { adb shell uiautomator dump /sdcard/$1.xml >/dev/null 2>&1; adb pull /sdcard/$1.xml /tmp/$1.xml >/dev/null 2>&1; cp /tmp/$1.xml evidence2/$1.xml 2>/dev/null; }
tap() { python3 tools/tap.py "$1" --file /tmp/$2.xml "${@:3}"; }
goto_settings() {
  # launch the app, get past the lock if it is up, then open the settings screen
  local i
  for i in 1 2 3 4 5; do
    dump nav
    if grep -q "التطبيق مقفول" /tmp/nav.xml 2>/dev/null; then
      echo "nav: locked, entering PIN"
      adb shell input tap 160 300
      sleep 1
      adb shell input text 1234
      sleep 2
      dump nav
      tap "فتح" nav || true
      sleep 5
      continue
    fi
    if grep -q "البيئة المعزولة" /tmp/nav.xml 2>/dev/null; then
      echo "nav: settings is open"
      return 0
    fi
    if grep -q "الإعدادات" /tmp/nav.xml 2>/dev/null; then
      tap "الإعدادات" nav || true
      sleep 5
      continue
    fi
    sleep 4
  done
  echo "nav: could not reach settings"
  return 1
}

unlock() {
  if grep -q "التطبيق مقفول" /tmp/$1.xml 2>/dev/null; then
    echo "app is locked, entering the test PIN"
    adb shell input text 1234
    sleep 2
    dump $1
    tap "فتح" $1 || true
    sleep 5
    dump $1
  fi
}

echo "=== 0. clean slate: remove the adb-provisioned profile"
adb shell pm remove-user 10 || true
sleep 3
adb shell pm list users | tr -d '\r'
adb install -r app/build/outputs/apk/debug/app-debug.apk

echo "=== 1. press the app's own setup button (in-app provisioning)"
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 7
goto_settings
dump p2
adb shell screencap -p /sdcard/p2.png && adb pull /sdcard/p2.png evidence2/p2.png
if ! python3 tools/tap.py "تفعيل البيئة" --file /tmp/p2.xml; then
  if ! python3 tools/tap.py "البيئة" --contains --file /tmp/p2.xml; then echo "setup button not found"; fi
fi
sleep 10
dump p3
adb shell screencap -p /sdcard/p3.png && adb pull /sdcard/p3.png evidence2/p3.png

echo "=== 1b. accept the device-admin prompt if it is up"
for i in 1 2 3 4 5 6; do
  if python3 tools/tap.py "Activate this device admin app" --file /tmp/p3.xml; then echo "admin prompt accepted"; break; fi
  if python3 tools/tap.py "Activate" --contains --file /tmp/p3.xml; then echo "admin prompt accepted (contains)"; break; fi
  if python3 tools/tap.py "تنشيط" --contains --file /tmp/p3.xml; then echo "admin prompt accepted (ar)"; break; fi
  sleep 3
  dump p3
done
sleep 8

echo "=== 2. accept the system provisioning confirmation"
for i in 1 2 3 4 5 6 7 8 9 10; do
  dump p4
  if python3 tools/tap.py "Set up" --contains --file /tmp/p4.xml; then echo "provisioning confirmation: Set up"; break; fi
  if python3 tools/tap.py "Continue" --contains --file /tmp/p4.xml; then echo "provisioning confirmation: Continue"; break; fi
  if python3 tools/tap.py "CONTINUE" --contains --file /tmp/p4.xml; then echo "provisioning confirmation: CONTINUE"; break; fi
  if python3 tools/tap.py "متابعة" --contains --file /tmp/p4.xml; then echo "provisioning confirmation: متابعة"; break; fi
  if python3 tools/tap.py "إنشاء" --contains --file /tmp/p4.xml; then echo "provisioning confirmation: إنشاء"; break; fi
  if python3 tools/tap.py "ابدأ" --contains --file /tmp/p4.xml; then echo "provisioning confirmation: ابدأ"; break; fi
  sleep 3
done
adb shell screencap -p /sdcard/p4.png && adb pull /sdcard/p4.png evidence2/p4.png

echo "=== 4. wait for the profile to appear"
NEWUSER=""
for i in $(seq 1 40); do
  NEWUSER=$(adb shell pm list users | tr -d '\r' | grep -o "UserInfo{[0-9]*" | tr -dc '0-9\n' | grep -v '^0$' | head -1)
  if [ -n "$NEWUSER" ]; then echo "profile user $NEWUSER up after $i polls"; break; fi
  sleep 5
done
adb shell pm list users | tr -d '\r'
echo "NEWUSER=${NEWUSER:-none}"
adb shell dumpsys device_policy | grep -i -A8 "Profile Owner" | head -25
adb logcat -d | grep -i -E "profile owner|PROVISIONING|ManagedProvisioning" | tail -15 || true

if [ -z "$NEWUSER" ]; then echo "NO PROFILE - in-app provisioning did not finish"; echo "PROVISION_RESULT=none"; exit 0; fi
echo "PROVISION_RESULT=user $NEWUSER"

echo "=== 5. install the manager inside the profile and open it there"
adb install --user "$NEWUSER" -r app/build/outputs/apk/debug/app-debug.apk || true
adb install --user "$NEWUSER" -r guest/build/outputs/apk/debug/guest-debug.apk || true
sleep 4
adb shell am start --user "$NEWUSER" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 8
dump p5
unlock p5
adb shell screencap -p /sdcard/p5.png && adb pull /sdcard/p5.png evidence2/p5.png
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/p5.xml | head -1
adb shell dumpsys device_policy | grep -i -E "Profile Owner|uid" | head -8

echo "=== 6. freeze one app to prove the admin is active for our uid"
LABEL=$(grep -o 'text="[^"]*"' /tmp/p5.xml | sed 's/text="//; s/"$//' | grep -v -E "الإعدادات|تطبيق جوه البيئة|MB Sandbox|^$" | head -1)
echo "freeze target: $LABEL"
tap "$LABEL" p5 --long
sleep 3
dump p6
tap "تجميد" p6
sleep 5
dump p7
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/p7.xml | head -1
adb shell screencap -p /sdcard/p7.png && adb pull /sdcard/p7.png evidence2/p7.png
adb logcat -d | grep -i -E "MBSandbox|setApplicationHidden" | tail -5 || true

echo "=== 7. wipe the profile from inside it"
dump p8
unlock p8
tap "الإعدادات" p8
sleep 5
for i in 1 2 3 4 5 6 7 8 9 10; do
  dump p9
  if grep -q "مسح كل حاجة جوه البيئة" /tmp/p9.xml; then echo "wipe card visible after $i swipes"; break; fi
  adb shell input swipe 180 560 180 160 250 || true
  sleep 2
done
tap "مسح كل حاجة جوه البيئة" p9
sleep 4
dump p10
tap "امسح" p10
sleep 8
echo "--- wipe log"
adb logcat -d | grep -i -E "MBSandbox.*wipe|wipeData" | tail -10 || true
echo "--- users after wipe"
adb shell pm list users | tr -d '\r'
adb shell screencap -p /sdcard/p11.png && adb pull /sdcard/p11.png evidence2/p11.png
if adb shell pm list users | tr -d '\r' | grep -q "$NEWUSER:"; then
  echo "WIPE_RESULT=profile still there"
else
  echo "WIPE_RESULT=profile gone"
fi
echo "PROVISION_WIPE_SCRIPT_DONE"
