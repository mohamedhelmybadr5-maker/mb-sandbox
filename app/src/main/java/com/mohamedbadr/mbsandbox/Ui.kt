package com.mohamedbadr.mbsandbox

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.text.InputType
import android.widget.EditText
import android.widget.Toast

/** Small shared UI helpers so the two screens stay short. */
object Ui {

    fun toast(ctx: Context, msg: String) = Toast.makeText(ctx, msg, Toast.LENGTH_LONG).show()

    fun askPin(activity: Activity, lock: LockManager, onUnlocked: () -> Unit) {
        val input = EditText(activity).apply {
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD
        }
        val dialog = AlertDialog.Builder(activity)
            .setTitle("التطبيق مقفول")
            .setView(input)
            .setCancelable(false)
            .setPositiveButton("فتح", null)
            .create()
        dialog.setOnShowListener {
            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                if (lock.check(input.text.toString())) {
                    dialog.dismiss()
                    onUnlocked()
                } else {
                    input.error = "الرمز غلط"
                    input.setText("")
                }
            }
        }
        dialog.show()
    }

    fun askNewPin(activity: Activity, lock: LockManager, onDone: () -> Unit) {
        val input = EditText(activity).apply {
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD
            hint = "4 أرقام على الأقل"
        }
        AlertDialog.Builder(activity)
            .setTitle(if (lock.hasPin()) "تغيير الرمز" else "تعيين رمز")
            .setView(input)
            .setNegativeButton("إلغاء", null)
            .setNeutralButton(if (lock.hasPin()) "شيل الرمز" else "بدون") { _, _ ->
                lock.clearPin()
                onDone()
            }
            .setPositiveButton("حفظ") { _, _ ->
                val pin = input.text.toString()
                if (pin.length < 4) toast(activity, "الرمز قصير") else {
                    lock.setPin(pin)
                    toast(activity, "الرمز اتحفظ")
                    onDone()
                }
            }
            .show()
    }

    fun dialNumber(activity: Activity, number: String) {
        try {
            activity.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$number")))
        } catch (e: Exception) {
            toast(activity, "مفيش تطبيق اتصال على الجهاز")
        }
    }
}
