package com.mohamedbadr.mbsandbox

import android.app.Activity
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.LauncherActivityInfo
import android.content.pm.LauncherApps
import android.graphics.Rect
import android.os.Bundle
import android.os.UserHandle
import android.os.UserManager

/** All the managed-profile work: provision, list, launch, hide, wipe. */
class ProfileManager(private val ctx: Context) {

    val dpm: DevicePolicyManager =
        ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager

    val admin: ComponentName = ComponentName(ctx, AdminReceiver::class.java)

    private val launcherApps: LauncherApps =
        ctx.getSystemService(Context.LAUNCHER_APPS_SERVICE) as LauncherApps

    private val userManager: UserManager =
        ctx.getSystemService(Context.USER_SERVICE) as UserManager

    fun supportsWorkProfile(): Boolean =
        ctx.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_MANAGED_USERS)

    fun isAdminActive(): Boolean = dpm.isAdminActive(admin)

    fun isProfileOwner(): Boolean = try {
        dpm.isProfileOwnerApp(ctx.packageName)
    } catch (e: Exception) {
        false
    }

    /**
     * The user the manager works on.
     * Running inside the managed profile we are its owner, so it is ourselves.
     * Running in the phone profile it is the other profile of this device.
     */
    fun workProfileUser(): UserHandle? {
        val self = android.os.Process.myUserHandle()
        if (isProfileOwner()) return self
        return userManager.userProfiles.firstOrNull { it != self }
    }

    fun hasWorkProfile(): Boolean = isProfileOwner() || userManager.userProfiles.any { it != android.os.Process.myUserHandle() }

    fun isProvisioningAllowed(): Boolean = try {
        dpm.isProvisioningAllowed(DevicePolicyManager.ACTION_PROVISION_MANAGED_PROFILE)
    } catch (e: Exception) {
        false
    }

    fun provisioningIntent(): Intent = Intent(DevicePolicyManager.ACTION_PROVISION_MANAGED_PROFILE).apply {
        // This extra is a Parcelable ComponentName, not a string: passing a flattened string makes
        // ManagedProvisioning answer "Neither the package name nor the component name of the admin
        // are supplied" and then "Can't set up device".
        putExtra(DevicePolicyManager.EXTRA_PROVISIONING_DEVICE_ADMIN_COMPONENT_NAME, admin)
        putExtra(DevicePolicyManager.EXTRA_PROVISIONING_SKIP_ENCRYPTION, true)
        // Android 14 wants a "role holder" downloaded from a trusted source before it will create
        // the profile. A sideloaded app is not a trusted source, so ask for offline provisioning;
        // without this the system answers "Can't set up device".
        putExtra("android.app.extra.PROVISIONING_ALLOW_OFFLINE", true)
    }

    fun apps(): List<LauncherActivityInfo> {
        val user = workProfileUser() ?: return emptyList()
        return try {
            launcherApps.getActivityList(null, user)
        } catch (e: Exception) {
            emptyList()
        }
    }

    /** Open our own manager inside the managed profile, where it is the profile owner. */
    fun launchSelfInProfile(): String? {
        val user = workProfileUser() ?: return "مفيش بيئة معزولة"
        val self = try {
            launcherApps.getActivityList(ctx.packageName, user).firstOrNull()
        } catch (e: Exception) {
            null
        } ?: return "نسخة المدير مش موجودة جوه البيئة"
        return try {
            launcherApps.startMainActivity(self.componentName, user, Rect(), Bundle())
            null
        } catch (e: Exception) {
            "مش قادر أفتح المدير جوه البيئة: ${e.message}"
        }
    }

    fun launch(info: LauncherActivityInfo): String? {
        val user = workProfileUser() ?: return "مفيش بيئة معزولة"
        return try {
            launcherApps.startMainActivity(info.componentName, user, Rect(), Bundle())
            null
        } catch (e: Exception) {
            "مش قادر أفتح ${info.label}: ${e.message}"
        }
    }

    fun setHidden(packageName: String, hidden: Boolean): String? {
        workProfileUser() ?: return "مفيش بيئة معزولة"
        if (!isProfileOwner()) {
            val cmd = if (hidden) WorkCommandActivity.CMD_FREEZE else WorkCommandActivity.CMD_UNFREEZE
            return sendToWorkProfile(packageName, cmd)
        }
        return try {
            dpm.setApplicationHidden(admin, packageName, hidden)
            null
        } catch (e: Exception) {
            "مش قادر أغير حالة $packageName: ${e.message}"
        }
    }

    private fun statusSender(context: android.content.Context): android.content.IntentSender {
        val intent = Intent(context, AdminReceiver::class.java).setAction("com.mohamedbadr.mbsandbox.UNINSTALL_STATUS")
        val flags = android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        return android.app.PendingIntent.getBroadcast(context, 0, intent, flags).intentSender
    }

    /** Remove one app from the profile. The rest of the profile is untouched. */
    fun uninstallFromProfile(pkg: String): String? {
        if (pkg == ctx.packageName) return "مش هقدر أشيل المدير نفسه من جوه البيئة"
        workProfileUser() ?: return "مفيش بيئة معزولة"
        if (!isProfileOwner()) return sendToWorkProfile(pkg, WorkCommandActivity.CMD_UNINSTALL)
        // Inside the profile we are the profile owner: hand off to the system uninstaller so the
        // user confirms it themselves. PackageInstaller.uninstall() from here is rejected by AppOps
        // (cross-user PendingIntent), so that is only the fallback.
        return try {
            ctx.startActivity(
                Intent(Intent.ACTION_DELETE, android.net.Uri.parse("package:$pkg"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            null
        } catch (e: Exception) {
            try {
                ctx.packageManager.packageInstaller.uninstall(pkg, statusSender(ctx))
                null
            } catch (e2: Exception) {
                "مش قادر أشيل $pkg: ${e2.message}"
            }
        }
    }

    /** Ask the copy of this app inside the profile to do the job, since it is the profile owner. */
    private fun sendToWorkProfile(pkg: String?, command: String): String? {
        return try {
            ctx.startActivity(WorkCommandActivity.commandIntent(command, pkg).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            null
        } catch (e: Exception) {
            "مش قادر أوصل لنسخة التطبيق جوه البيئة: ${e.message}"
        }
    }

    private val prefs = ctx.getSharedPreferences("frozen", Context.MODE_PRIVATE)

    /** Hidden apps disappear from the launcher list, so we keep our own note of them. */
    fun rememberFrozen(packageName: String, label: String) {
        prefs.edit().putString(packageName, label).apply()
    }

    fun forgetFrozen(packageName: String) {
        prefs.edit().remove(packageName).apply()
    }

    fun frozenApps(): List<Pair<String, String>> =
        prefs.all.mapNotNull { (k, v) -> if (v is String) k to v else null }.sortedBy { it.second }

    fun isHidden(packageName: String): Boolean = try {
        dpm.isApplicationHidden(admin, packageName)
    } catch (e: Exception) {
        false
    }

    fun wipe(): String? {
        if (!isProfileOwner()) return sendToWorkProfile(null, WorkCommandActivity.CMD_WIPE)
        return try {
            android.util.Log.i("MBSandbox", "wipe: calling wipeData for profile user ${workProfileUser()}")
            dpm.wipeData(0)
            android.util.Log.i("MBSandbox", "wipe: wipeData returned without exception")
            null
        } catch (e: Exception) {
            android.util.Log.e("MBSandbox", "wipe: failed ${e.javaClass.simpleName}: ${e.message}")
            "النظام رفض مسح البيئة من جوه التطبيق. تقدر تشيلها من إعدادات أندرويد ← الحسابات ← بيئة العمل ← إزالة."
        }
    }

    fun requestAdmin(activity: Activity, code: Int) {
        val i = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN).apply {
            putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, admin)
            putExtra(
                DevicePolicyManager.EXTRA_ADD_EXPLANATION,
                "محتاج الصلاحية دي عشان أقدر أنشئ بيئة معزولة وأديرها."
            )
        }
        activity.startActivityForResult(i, code)
    }
}
