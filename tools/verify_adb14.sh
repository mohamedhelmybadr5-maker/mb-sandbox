#!/usr/bin/env bash
# Can a computer with adb still create a managed profile on Android 14, and does our app work in it?
set -x
OUT=${OUTDIR:-evidence5}
mkdir -p "$OUT"

dump() { adb shell uiautomator dump /sdcard/$1.xml >/dev/null 2>&1; adb pull /sdcard/$1.xml /tmp/$1.xml >/dev/null 2>&1; cp /tmp/$1.xml "$OUT"/$1.xml 2>/dev/null; }
tap() { python3 tools/tap.py "$1" --file /tmp/$2.xml "${@:3}"; }

echo "=== android version"; adb shell getprop ro.build.version.release; adb shell getprop ro.build.version.sdk
adb install -r app/build/outputs/apk/debug/app-debug.apk

echo "=== 1. create a managed profile user with adb"
adb shell pm create-user --profileOf 0 --managed TestProfile > "$OUT/createuser.txt" 2>&1 || true
cat "$OUT/createuser.txt"
sleep 3
adb shell pm list users | tr -d '\r' | tee "$OUT/users-after-create.txt"
NEWUSER=$(adb shell pm list users | tr -d '\r' | grep -o "UserInfo{[0-9]*" | tr -dc '0-9\n' | grep -v '^0$' | head -1)
echo "NEWUSER=${NEWUSER:-none}"
if [ -z "$NEWUSER" ]; then echo "CREATE_USER_REFUSED=yes"; echo "ADB14_RESULT=no profile"; exit 0; fi

echo "=== 2. install our app inside the new user and make it profile owner"
adb install --user "$NEWUSER" -r app/build/outputs/apk/debug/app-debug.apk || true
adb install --user "$NEWUSER" -r guest/build/outputs/apk/debug/guest-debug.apk || true
adb shell dpm set-profile-owner --user "$NEWUSER" com.mohamedbadr.mbsandbox/.AdminReceiver > "$OUT/dpm.txt" 2>&1 || true
cat "$OUT/dpm.txt"

echo "=== 3. device policy state"
adb shell dumpsys device_policy > "$OUT/device_policy.txt" 2>&1 || true
grep -i -A8 "Profile Owner" "$OUT/device_policy.txt" | head -20
adb shell pm list packages --user "$NEWUSER" | grep mbsandbox || echo "our app not listed in the profile"

echo "=== 4. open the manager inside the profile and freeze one app"
adb shell am start --user "$NEWUSER" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 8
dump a1
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/a1.xml | head -1
LABEL=$(grep -o 'text="[^"]*"' /tmp/a1.xml | sed 's/text="//; s/"$//' | grep -v -E "الإعدادات|تطبيق جوه البيئة|MB Sandbox|^$" | head -1)
echo "freeze target: $LABEL"
tap "$LABEL" a1 --long
sleep 3
dump a2
tap "تجميد" a2
sleep 5
dump a3
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/a3.xml | head -1
adb shell screencap -p /sdcard/a3.png && adb pull /sdcard/a3.png "$OUT"/a3.png

echo "=== 5. wipe the profile from inside it"
dump a4
tap "الإعدادات" a4
sleep 5
for i in 1 2 3 4 5 6 7 8 9 10; do
  dump a5
  if grep -q "مسح كل حاجة جوه البيئة" /tmp/a5.xml; then echo "wipe card visible after $i swipes"; break; fi
  adb shell input swipe 180 560 180 160 250 || true
  sleep 2
done
tap "مسح كل حاجة جوه البيئة" a5
sleep 4
dump a6
tap "امسح" a6
sleep 10
echo "--- wipe log"
adb logcat -d | grep -i -E "MBSandbox.*wipe|wipeData" | tail -8 || true
echo "--- users after wipe"
adb shell pm list users | tr -d '\r'
adb shell screencap -p /sdcard/a7.png && adb pull /sdcard/a7.png "$OUT"/a7.png
if adb shell pm list users | tr -d '\r' | grep -q "$NEWUSER:"; then
  echo "WIPE14_RESULT=profile still there"
else
  echo "WIPE14_RESULT=profile gone"
fi
echo "ADB14_SCRIPT_DONE"
