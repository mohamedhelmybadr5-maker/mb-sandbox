package com.mohamedbadr.mbsandbox

import android.content.Context
import java.security.MessageDigest
import java.security.SecureRandom

/** A local PIN gate. Nothing leaves the device: only a salted hash is stored. */
class LockManager(private val ctx: Context) {

    private val prefs = ctx.getSharedPreferences("lock", Context.MODE_PRIVATE)

    fun hasPin(): Boolean = prefs.contains("pin_hash") && prefs.contains("pin_salt")

    fun setPin(pin: String) {
        val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
        prefs.edit()
            .putString("pin_salt", salt.joinToString("") { "%02x".format(it) })
            .putString("pin_hash", hash(pin, salt))
            .apply()
    }

    fun clearPin() {
        prefs.edit().remove("pin_hash").remove("pin_salt").apply()
    }

    fun check(pin: String): Boolean {
        val saltHex = prefs.getString("pin_salt", null) ?: return false
        val salt = ByteArray(saltHex.length / 2) { saltHex.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
        return hash(pin, salt) == prefs.getString("pin_hash", null)
    }

    private fun hash(pin: String, salt: ByteArray): String {
        val md = MessageDigest.getInstance("SHA-256")
        md.update(salt)
        md.update(pin.toByteArray())
        return md.digest().joinToString("") { "%02x".format(it) }
    }
}
