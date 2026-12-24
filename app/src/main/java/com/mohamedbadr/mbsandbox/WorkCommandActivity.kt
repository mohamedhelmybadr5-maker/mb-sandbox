package com.mohamedbadr.mbsandbox

import android.app.Activity
import android.content.Context
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import android.widget.Toast

/**
 * Runs inside the managed profile, where this app is the profile owner.
 * The manager in the phone profile sends its freeze/unfreeze/wipe commands here,
 * because only the profile owner is allowed to do those things.
 */
class WorkCommandActivity : Activity() {

    companion object {
        const val ACTION = "com.mohamedbadr.mbsandbox.action.WORK_COMMAND"
        const val EXTRA_COMMAND = "command"
        const val EXTRA_PACKAGE = "package"
        const val CMD_FREEZE = "freeze"
        const val CMD_UNFREEZE = "unfreeze"
        const val CMD_WIPE = "wipe"
        const val CMD_UNINSTALL = "uninstall"

        /** Allow the phone profile to reach this component. Only the profile owner can do this. */
        fun ensureCrossProfileFilter(context: Context, dpm: DevicePolicyManager, admin: ComponentName) {
            try {
                val filter = IntentFilter(ACTION).apply { addCategory(Intent.CATEGORY_DEFAULT) }
                dpm.addCrossProfileIntentFilter(
                    admin,
                    filter,
                    DevicePolicyManager.FLAG_PARENT_CAN_ACCESS_MANAGED
                )
                android.util.Log.i("MBSandbox", "cross-profile command filter registered")
            } catch (e: Exception) {
                // already added, or not the profile owner: nothing to do
            }
        }

        /**
         * Implicit on purpose: an explicit component would resolve inside the phone profile.
         * The profile owner adds a cross-profile filter for this action, so the system routes
         * it to the copy of this app inside the managed profile.
         */
        fun commandIntent(command: String, target: String?): Intent =
            Intent(ACTION).apply {
                addCategory(Intent.CATEGORY_DEFAULT)
                putExtra(EXTRA_COMMAND, command)
                if (target != null) putExtra(EXTRA_PACKAGE, target)
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val dpm = getSystemService(DevicePolicyManager::class.java)
        val admin = ComponentName(this, AdminReceiver::class.java)

        if (dpm == null || !dpm.isProfileOwnerApp(packageName)) {
            Toast.makeText(this, "الأمر ده لازم يتنفذ جوه البيئة المعزولة", Toast.LENGTH_SHORT).show()
            finish()
            return
        }
        ensureCrossProfileFilter(this, dpm, admin)

        val cmd = intent?.getStringExtra(EXTRA_COMMAND)
        android.util.Log.i("MBSandbox", "work command received: $cmd pkg=${intent?.getStringExtra(EXTRA_PACKAGE)}")
        when (cmd) {
            CMD_FREEZE -> dpm.setApplicationHidden(admin, intent.getStringExtra(EXTRA_PACKAGE) ?: "", true)
            CMD_UNFREEZE -> dpm.setApplicationHidden(admin, intent.getStringExtra(EXTRA_PACKAGE) ?: "", false)
            CMD_WIPE -> dpm.wipeData(0)
            CMD_UNINSTALL -> {
                val target = intent.getStringExtra(EXTRA_PACKAGE) ?: ""
                if (target.isNotEmpty() && target != packageName) {
                    val cbIntent = Intent(this, AdminReceiver::class.java).setAction("com.mohamedbadr.mbsandbox.UNINSTALL_STATUS")
                    val cbFlags = android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
                    val sender = android.app.PendingIntent.getBroadcast(this, 0, cbIntent, cbFlags).intentSender
                    packageManager.packageInstaller.uninstall(target, sender)
                }
            }
        }
        finish()
    }
}
