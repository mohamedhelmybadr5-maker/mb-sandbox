#!/usr/bin/env bash
# Drives the app on a real emulator: provisioning flow, work profile, guest app, storage, freeze.
set -x
mkdir -p evidence

adb install -r app/build/outputs/apk/debug/app-debug.apk
adb install -r guest/build/outputs/apk/debug/guest-debug.apk
adb shell pm list packages | grep -E 'mbsandbox|guest' || true

# app icon at real size, on the system's own app-info screen
adb shell am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:com.mohamedbadr.mbsandbox || true
sleep 5
adb shell screencap -p /sdcard/00-icon.png && adb pull /sdcard/00-icon.png evidence/00-icon.png
adb shell input keyevent KEYCODE_HOME || true
sleep 2

# 1. home screen in the phone profile
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 6
adb shell screencap -p /sdcard/01-home.png && adb pull /sdcard/01-home.png evidence/01-home.png
adb shell uiautomator dump /sdcard/ui1.xml && adb pull /sdcard/ui1.xml /tmp/ui1.xml && cp /tmp/ui1.xml evidence/ui1.xml
python3 tools/tap.py "الإعدادات" --file /tmp/ui1.xml || true
sleep 4
adb shell screencap -p /sdcard/02-settings.png && adb pull /sdcard/02-settings.png evidence/02-settings.png
adb shell uiautomator dump /sdcard/ui2s.xml && adb pull /sdcard/ui2s.xml /tmp/ui2s.xml && cp /tmp/ui2s.xml evidence/ui2s.xml

# 2. the setup button must open the system provisioning flow
python3 tools/tap.py "تفعيل البيئة" --file /tmp/ui2s.xml || true
sleep 6
adb shell screencap -p /sdcard/02-provisioning.png && adb pull /sdcard/02-provisioning.png evidence/02-provisioning.png
adb shell uiautomator dump /sdcard/ui2.xml && adb pull /sdcard/ui2.xml /tmp/ui2.xml && cp /tmp/ui2.xml evidence/ui2.xml
adb shell input keyevent KEYCODE_BACK || true

# 3. create the managed profile the way the system wizard would, then make our DPC its owner
adb shell pm create-user --profileOf 0 --managed MBSandbox 2>&1 | tee /tmp/createuser.txt || true
adb shell pm list users | tr -d '\r' | tee /tmp/users.txt
USERID=$(sed -n 's/.*user id \([0-9][0-9]*\).*/\1/p' /tmp/createuser.txt | head -1)
if [ -z "$USERID" ]; then USERID=$(sed -n 's/.*{\([0-9][0-9]*\):MBSandbox.*/\1/p' /tmp/users.txt | head -1); fi
echo "WORK_PROFILE_USER=$USERID"
if [ -z "$USERID" ]; then echo "no managed profile"; exit 1; fi

adb install --user "$USERID" -r app/build/outputs/apk/debug/app-debug.apk || true
adb install --user "$USERID" -r guest/build/outputs/apk/debug/guest-debug.apk || true
adb shell dpm set-profile-owner --user "$USERID" com.mohamedbadr.mbsandbox/.AdminReceiver 2>&1 | tee /tmp/dpm.txt || true
adb shell dumpsys device_policy | grep -i "profile owner" | head -10 || true

# 4. the manager inside the profile is the profile owner there
adb shell am start-user "$USERID" || true
sleep 5
adb shell am unlock-user "$USERID" || true
sleep 3
adb shell am get-current-user || true
adb shell am start --user "$USERID" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 8
adb shell screencap -p /sdcard/03-profile-manager.png && adb pull /sdcard/03-profile-manager.png evidence/03-profile-manager.png
adb shell uiautomator dump /sdcard/ui3.xml && adb pull /sdcard/ui3.xml /tmp/ui3.xml && cp /tmp/ui3.xml evidence/ui3.xml

# 4b. freeze an app from INSIDE the profile (profile owner path): long-press the icon, then the menu
python3 tools/tap.py "Camera" --long --file /tmp/ui3.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui3m.xml && adb pull /sdcard/ui3m.xml /tmp/ui3m.xml && cp /tmp/ui3m.xml evidence/ui3m.xml
python3 tools/tap.py "تجميد" --file /tmp/ui3m.xml || true
sleep 6
adb shell uiautomator dump /sdcard/ui3b.xml && adb pull /sdcard/ui3b.xml /tmp/ui3b.xml && cp /tmp/ui3b.xml evidence/ui3b.xml
echo "count after inside-profile freeze:"; grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/ui3b.xml || true
adb shell dumpsys device_policy | grep -i -E "hidden|Camera" | head -5 || true
python3 tools/tap.py "Camera" --long --file /tmp/ui3b.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui3m2.xml && adb pull /sdcard/ui3m2.xml /tmp/ui3m2.xml && cp /tmp/ui3m2.xml evidence/ui3m2.xml
python3 tools/tap.py "إلغاء التجميد" --file /tmp/ui3m2.xml || true
sleep 4
adb shell uiautomator dump /sdcard/ui3c.xml && adb pull /sdcard/ui3c.xml /tmp/ui3c.xml && cp /tmp/ui3c.xml evidence/ui3c.xml
echo "count after unfreeze:"; grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/ui3c.xml || true

# 5. launch the guest app from the manager
python3 tools/tap.py "تطبيق تجريبي" "فتح" --file /tmp/ui3.xml || true
sleep 7
adb shell dumpsys activity activities | grep -i -E "mbsandbox|guest" | head -10 || true
adb shell screencap -p /sdcard/04-guest-running.png && adb pull /sdcard/04-guest-running.png evidence/04-guest-running.png
adb shell ps -A | grep guest || true
adb shell dumpsys activity activities | grep -i guest | head -10 || true

# 6. guest storage lives under the profile user id
adb root || true
sleep 3
adb shell ls -la /data/user/ || true
adb shell ls -la "/data/user/$USERID/" | grep -i guest || true

# 7. freeze from the manager
adb shell am force-stop --user "$USERID" com.mohamedbadr.mbsandbox || true
adb shell am start --user "$USERID" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 6
adb shell uiautomator dump /sdcard/ui5.xml && adb pull /sdcard/ui5.xml /tmp/ui5.xml && cp /tmp/ui5.xml evidence/ui5.xml
python3 tools/tap.py "تطبيق تجريبي" "تجميد" --file /tmp/ui5.xml || true
sleep 5
adb shell screencap -p /sdcard/05-frozen.png && adb pull /sdcard/05-frozen.png evidence/05-frozen.png

# 8. freeze from the phone profile through the cross-profile command channel
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 6
adb shell uiautomator dump /sdcard/ui6.xml && adb pull /sdcard/ui6.xml /tmp/ui6.xml && cp /tmp/ui6.xml evidence/ui6.xml
adb shell screencap -p /sdcard/06-phone-side.png && adb pull /sdcard/06-phone-side.png evidence/06-phone-side.png
python3 tools/tap.py "إدارة البيئة من جواها" --file /tmp/ui6.xml || true
sleep 6
adb shell screencap -p /sdcard/07-after-freeze.png && adb pull /sdcard/07-after-freeze.png evidence/07-after-freeze.png
adb shell cmd package dump com.mohamedbadr.guest 2>/dev/null | grep -i -E "hidden|suspended" | head -5 || true
sleep 6
adb shell screencap -p /sdcard/07-work-manager.png && adb pull /sdcard/07-work-manager.png evidence/07-work-manager.png
adb shell uiautomator dump /sdcard/ui7.xml && adb pull /sdcard/ui7.xml /tmp/ui7.xml && cp /tmp/ui7.xml evidence/ui7.xml
grep -o 'text="[0-9]* تطبيق"' /tmp/ui6.xml /tmp/ui7.xml || true
adb shell dumpsys package com.mohamedbadr.guest | grep -i -E "hidden=|suspended=" | head -5 || true

# --- 8b. remove one app from INSIDE the profile (profile owner path)
adb shell am force-stop com.mohamedbadr.mbsandbox || true
adb shell am start --user "$USERID" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 6
adb shell uiautomator dump /sdcard/ui30.xml && adb pull /sdcard/ui30.xml /tmp/ui30.xml && cp /tmp/ui30.xml evidence/ui30.xml
echo -n "apps before remove: "; grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/ui30.xml | head -1
# scroll to the guest app and long-press it (it is a normal app; system apps cannot be uninstalled per user)
for i in 1 2 3 4 5 6; do
  adb shell uiautomator dump /sdcard/ui30.xml >/dev/null && adb pull /sdcard/ui30.xml /tmp/ui30.xml >/dev/null
  if grep -q 'text="تطبيق تجريبي"' /tmp/ui30.xml; then break; fi
  adb shell input swipe 180 560 180 240 250 || true
  sleep 2
done
cp /tmp/ui30.xml evidence/ui30.xml
python3 tools/tap.py "تطبيق تجريبي" --long --file /tmp/ui30.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui31.xml && adb pull /sdcard/ui31.xml /tmp/ui31.xml && cp /tmp/ui31.xml evidence/ui31.xml
python3 tools/tap.py "إزالة من البيئة" --file /tmp/ui31.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui32.xml && adb pull /sdcard/ui32.xml /tmp/ui32.xml && cp /tmp/ui32.xml evidence/ui32.xml
python3 tools/tap.py "إزالة" --file /tmp/ui32.xml || true
sleep 5
# our app hands off to the system uninstaller inside the profile
for i in 1 2 3 4; do
  adb shell uiautomator dump /sdcard/ui33.xml >/dev/null && adb pull /sdcard/ui33.xml /tmp/ui33.xml >/dev/null
  cp /tmp/ui33.xml evidence/ui33.xml
  if grep -q 'text="OK"' /tmp/ui33.xml; then python3 tools/tap.py "OK" --file /tmp/ui33.xml || true; echo "system uninstaller accepted"; break; fi
  if grep -q 'text="موافق"' /tmp/ui33.xml; then python3 tools/tap.py "موافق" --file /tmp/ui33.xml || true; echo "system uninstaller accepted (ar)"; break; fi
  sleep 3
done
sleep 8
echo "guest still in profile?"; adb shell pm list packages --user "$USERID" | grep -i guest || echo "GUEST GONE from profile"
echo "guest still on the phone?"; adb shell pm list packages --user 0 | grep -i guest || echo "guest not on phone"

# --- 9. cross-profile commands from the PHONE profile (the real hole being tested)
adb shell am force-stop com.mohamedbadr.mbsandbox || true
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 6
adb shell uiautomator dump /sdcard/ui8.xml && adb pull /sdcard/ui8.xml /tmp/ui8.xml && cp /tmp/ui8.xml evidence/ui8.xml
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/ui8.xml || true

echo "--- freeze Camera from the phone side"
python3 tools/tap.py "Camera" --long --file /tmp/ui8.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui8m.xml && adb pull /sdcard/ui8m.xml /tmp/ui8m.xml && cp /tmp/ui8m.xml evidence/ui8m.xml
python3 tools/tap.py "تجميد" --file /tmp/ui8m.xml || true
sleep 6
adb shell uiautomator dump /sdcard/ui9.xml && adb pull /sdcard/ui9.xml /tmp/ui9.xml && cp /tmp/ui9.xml evidence/ui9.xml
grep -o 'text="[0-9]* تطبيق جوه البيئة"' /tmp/ui9.xml || true
adb shell dumpsys package com.google.android.apps.camera 2>/dev/null | grep -i -E "hidden=" | head -3 || true

echo "--- remove one app from the phone side"
python3 tools/tap.py "Chrome" --long --file /tmp/ui9.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui9m.xml && adb pull /sdcard/ui9m.xml /tmp/ui9m.xml && cp /tmp/ui9m.xml evidence/ui9m.xml
python3 tools/tap.py "إزالة من البيئة" --file /tmp/ui9m.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui9d.xml && adb pull /sdcard/ui9d.xml /tmp/ui9d.xml && cp /tmp/ui9d.xml evidence/ui9d.xml
python3 tools/tap.py "إزالة" --file /tmp/ui9d.xml || true
sleep 8
echo "chrome still in profile?"; adb shell pm list packages --user "$USERID" | grep -i chrome || echo "chrome gone"
adb shell uiautomator dump /sdcard/ui10.xml && adb pull /sdcard/ui10.xml /tmp/ui10.xml && cp /tmp/ui10.xml evidence/ui10.xml

echo "--- wipe the whole profile from INSIDE the profile (that is where the owner lives)"
adb shell am force-stop --user "$USERID" com.mohamedbadr.mbsandbox || true
adb shell am start --user "$USERID" -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 6
adb shell uiautomator dump /sdcard/ui10.xml && adb pull /sdcard/ui10.xml /tmp/ui10.xml && cp /tmp/ui10.xml evidence/ui10.xml
python3 tools/tap.py "الإعدادات" --file /tmp/ui10.xml || true
sleep 4
adb shell uiautomator dump /sdcard/ui11.xml && adb pull /sdcard/ui11.xml /tmp/ui11.xml && cp /tmp/ui11.xml evidence/ui11.xml
# scroll until the wipe card is actually on screen
for i in 1 2 3 4 5 6 7 8 9 10; do
  adb shell uiautomator dump /sdcard/ui11b.xml >/dev/null && adb pull /sdcard/ui11b.xml /tmp/ui11b.xml >/dev/null
  if grep -q "مسح كل حاجة جوه البيئة" /tmp/ui11b.xml; then echo "wipe card visible after $i swipes"; break; fi
  adb shell input swipe 180 560 180 160 250 || true
  sleep 2
done
cp /tmp/ui11b.xml evidence/ui11b.xml
python3 tools/tap.py "مسح كل حاجة جوه البيئة" --file /tmp/ui11b.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui12.xml && adb pull /sdcard/ui12.xml /tmp/ui12.xml && cp /tmp/ui12.xml evidence/ui12.xml
python3 tools/tap.py "امسح" --file /tmp/ui12.xml || true
sleep 6
for i in 1 2 3 4 5; do
  adb shell uiautomator dump /sdcard/ui13.xml >/dev/null && adb pull /sdcard/ui13.xml /tmp/ui13.xml >/dev/null
  cp /tmp/ui13.xml evidence/ui13.xml
  if ! grep -q "مسح البيئة بالكامل" /tmp/ui13.xml; then echo "wipe dialog closed after $i"; break; fi
  echo "wipe dialog still up, retrying the confirm button"
  python3 tools/tap.py "امسح" --file /tmp/ui13.xml || true
  sleep 5
done
echo "--- wipe / device policy log"
adb logcat -d | grep -i -E "MBSandbox.*wipe|wipeData" | tail -10 || true
adb shell dumpsys device_policy | grep -i -E "profile owner|wipe" | head -8 || true
echo "profile after wipe:"; adb shell pm list users | tr -d '\r' || true
adb shell screencap -p /sdcard/08-after-wipe.png && adb pull /sdcard/08-after-wipe.png evidence/08-after-wipe.png

# --- 9b. app lock: set a PIN, then prove the manager is gated
adb shell am force-stop com.mohamedbadr.mbsandbox || true
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 5
adb shell uiautomator dump /sdcard/ui40.xml && adb pull /sdcard/ui40.xml /tmp/ui40.xml >/dev/null
python3 tools/tap.py "الإعدادات" --file /tmp/ui40.xml || true
sleep 4
for i in 1 2 3 4 5 6; do
  adb shell uiautomator dump /sdcard/ui41.xml >/dev/null && adb pull /sdcard/ui41.xml /tmp/ui41.xml >/dev/null
  if grep -q 'text="تعيين رمز"' /tmp/ui41.xml; then break; fi
  adb shell input swipe 180 560 180 200 250 || true
  sleep 2
done
cp /tmp/ui41.xml evidence/ui41.xml
python3 tools/tap.py "تعيين رمز" --file /tmp/ui41.xml || true
sleep 3
adb shell input text 1234 || true
sleep 1
adb shell uiautomator dump /sdcard/ui42.xml >/dev/null && adb pull /sdcard/ui42.xml /tmp/ui42.xml >/dev/null
python3 tools/tap.py "حفظ" --file /tmp/ui42.xml || true
sleep 3
adb shell am force-stop com.mohamedbadr.mbsandbox || true
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 5
adb shell uiautomator dump /sdcard/ui43.xml && adb pull /sdcard/ui43.xml /tmp/ui43.xml >/dev/null && cp /tmp/ui43.xml evidence/ui43.xml
echo "--- locked screen:"; grep -o 'text="[^"]*"' /tmp/ui43.xml | grep -v 'text=""' | head -6
adb shell screencap -p /sdcard/11-lock.png && adb pull /sdcard/11-lock.png evidence/11-lock.png
adb shell input text 1234 || true
sleep 1
python3 tools/tap.py "فتح" --file /tmp/ui43.xml || true
sleep 3
adb shell uiautomator dump /sdcard/ui44.xml && adb pull /sdcard/ui44.xml /tmp/ui44.xml >/dev/null && cp /tmp/ui44.xml evidence/ui44.xml
echo "--- after PIN:"; grep -o 'text="[^"]*"' /tmp/ui44.xml | grep -v 'text=""' | head -4

# --- 10. VPN: bring a tunnel up from a bundled config, then prove the kill switch
echo "--- baseline connectivity before any tunnel"
adb shell ping -c 2 -W 3 8.8.8.8 || true
echo "--- baseline to the emulator gateway (internet ICMP is flaky on this image)"
adb shell ping -c 2 -W 3 10.0.2.2 || true
adb shell dumpsys connectivity | grep -i -E "NetworkAgentInfo" | head -3 || true

adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 5
adb shell uiautomator dump /sdcard/ui20.xml && adb pull /sdcard/ui20.xml /tmp/ui20.xml && cp /tmp/ui20.xml evidence/ui20.xml
python3 tools/tap.py "الإعدادات" --file /tmp/ui20.xml || true
sleep 4

# scroll until the first country's connect button is on screen
for i in 1 2 3 4 5 6; do
  adb shell uiautomator dump /sdcard/ui21.xml >/dev/null && adb pull /sdcard/ui21.xml /tmp/ui21.xml >/dev/null
  if grep -q 'text="اتصال"' /tmp/ui21.xml; then echo "connect button visible after $i dumps"; break; fi
  adb shell input swipe 180 560 180 200 250 || true
  sleep 2
done
cp /tmp/ui21.xml evidence/ui21.xml
python3 tools/tap.py "اتصال" --file /tmp/ui21.xml || true

# the consent dialog takes a moment to appear - wait for it, then accept
for i in 1 2 3 4 5 6; do
  sleep 3
  adb shell uiautomator dump /sdcard/ui22.xml >/dev/null && adb pull /sdcard/ui22.xml /tmp/ui22.xml >/dev/null
  if grep -q 'Connection request' /tmp/ui22.xml || grep -q 'text="OK"' /tmp/ui22.xml; then echo "consent dialog up after $i tries"; break; fi
done
cp /tmp/ui22.xml evidence/ui22.xml
python3 tools/tap.py "OK" --file /tmp/ui22.xml || true
python3 tools/tap.py "موافق" --file /tmp/ui22.xml || true
python3 tools/tap.py "السماح" --file /tmp/ui22.xml || true

# the tunnel takes a few seconds to come up after consent - poll for it
TUNNEL=""
for i in 1 2 3 4 5 6 7 8 9 10; do
  sleep 4
  if adb shell ip addr show 2>/dev/null | grep -qE "tun[0-9]|wg[0-9]"; then TUNNEL=yes; echo "tunnel interface up after $i polls"; break; fi
done
adb shell screencap -p /sdcard/09-vpn.png && adb pull /sdcard/09-vpn.png evidence/09-vpn.png
echo "--- app state after connect"; adb shell uiautomator dump /sdcard/ui23.xml >/dev/null && adb pull /sdcard/ui23.xml /tmp/ui23.xml >/dev/null && cp /tmp/ui23.xml evidence/ui23.xml
grep -o 'text="[^"]*متصل[^"]*"' /tmp/ui23.xml || echo "app does not report connected"
echo "--- wireguard log"
adb logcat -d | grep -i -E "WireGuard|GoBackend" | tail -10 || true
echo "--- vpn service record"; adb shell dumpsys activity services com.mohamedbadr.mbsandbox | grep -i -E "ServiceRecord|VpnService|wireguard" | head -8 || true
echo "--- system vpn"; adb shell dumpsys connectivity | grep -i -E "VPN" | head -8 || true
echo "--- interfaces"; adb shell ip addr show | grep -E "^[0-9]+: |tun[0-9]|wg[0-9]|inet " | head -14
echo "--- vpn state"; adb shell dumpsys connectivity | grep -i -E "VPN|tun" | head -10 || true
echo "--- our vpn service"; adb shell dumpsys activity services com.mohamedbadr.mbsandbox | grep -i -E "ServiceRecord|VpnService" | head -5 || true
echo "--- routes through the tunnel"; adb shell ip route | head -6
echo "--- traffic with tunnel up"; adb shell ping -c 2 -W 3 8.8.8.8 || true
echo "TUNNEL_RESULT=${TUNNEL:-none}"

echo "--- kill switch: always-on + lockdown, then kill the app"
adb shell settings put secure always_on_vpn_app com.mohamedbadr.mbsandbox || true
adb shell settings put secure always_on_vpn_lockdown 1 || true
sleep 3
adb shell am force-stop com.mohamedbadr.mbsandbox || true
sleep 6
echo "traffic with tunnel down and kill switch on:"; adb shell ping -c 2 -W 3 8.8.8.8 || echo "PING FAILED - traffic blocked"
echo "gateway with tunnel down and kill switch on:"; adb shell ping -c 2 -W 3 10.0.2.2 || echo "GATEWAY BLOCKED - kill switch is holding"
adb shell screencap -p /sdcard/10-killswitch.png && adb pull /sdcard/10-killswitch.png evidence/10-killswitch.png
echo "--- lockdown state"; adb shell settings get secure always_on_vpn_lockdown || true; adb shell dumpsys connectivity | grep -i -E "lockdown|always-on" | head -5 || true
adb shell settings put secure always_on_vpn_lockdown 0 || true
adb shell settings delete secure always_on_vpn_app || true

# settings scrolled to the bottom: the about card with the developer credit
adb shell am force-stop com.mohamedbadr.mbsandbox || true
adb shell am start -n com.mohamedbadr.mbsandbox/.HomeActivity
sleep 5
adb shell uiautomator dump /sdcard/ui50.xml >/dev/null && adb pull /sdcard/ui50.xml /tmp/ui50.xml >/dev/null
if grep -q "التطبيق مقفول" /tmp/ui50.xml; then
  echo "app is locked, unlocking with the test PIN"
  adb shell input text 1234
  sleep 2
  adb shell uiautomator dump /sdcard/ui50b.xml >/dev/null && adb pull /sdcard/ui50b.xml /tmp/ui50b.xml >/dev/null
  python3 tools/tap.py "فتح" --file /tmp/ui50b.xml || true
  sleep 4
  adb shell uiautomator dump /sdcard/ui50.xml >/dev/null && adb pull /sdcard/ui50.xml /tmp/ui50.xml >/dev/null
fi
cp /tmp/ui50.xml evidence/ui50.xml
python3 tools/tap.py "الإعدادات" --file /tmp/ui50.xml || true
sleep 4
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  adb shell uiautomator dump /sdcard/ui51.xml >/dev/null && adb pull /sdcard/ui51.xml /tmp/ui51.xml >/dev/null
  if grep -q "01040982518" /tmp/ui51.xml; then echo "credit card on screen after $i swipes"; break; fi
  adb shell input swipe 180 560 180 160 250 || true
  sleep 1
done
sleep 1
adb shell screencap -p /sdcard/12-about.png && adb pull /sdcard/12-about.png evidence/12-about.png
adb shell uiautomator dump /sdcard/ui51.xml >/dev/null && adb pull /sdcard/ui51.xml /tmp/ui51.xml >/dev/null && cp /tmp/ui51.xml evidence/ui51.xml
grep -o 'text="[^"]*01040982518[^"]*"' /tmp/ui51.xml || echo "credit not on screen"

adb logcat -d | grep -i -E "MBSandbox|WORK_COMMAND|work command" | tail -20 > evidence/commands.log || true
adb logcat -d > evidence/logcat.txt || true
echo "VERIFY SCRIPT DONE"
