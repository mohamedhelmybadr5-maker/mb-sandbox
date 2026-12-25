package com.mohamedbadr.mbsandbox

import android.app.admin.DeviceAdminReceiver
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent

class AdminReceiver : DeviceAdminReceiver() {

    override fun onProfileProvisioningComplete(context: Context, intent: Intent) {
        val dpm = context.getSystemService(DevicePolicyManager::class.java) ?: return
        val admin = ComponentName(context, AdminReceiver::class.java)
        try {
            dpm.setProfileName(admin, "MB Sandbox")
        } catch (e: Exception) {
        }
        WorkCommandActivity.ensureCrossProfileFilter(context, dpm, admin)
    }
}
