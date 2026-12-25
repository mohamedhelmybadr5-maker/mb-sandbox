package com.mohamedbadr.mbsandbox

/**
 * The preloaded WireGuard configs that ship inside the APK.
 *
 * TURN THIS OFF BEFORE PUBLISHING THE APP.
 * These are the owner's own Proton VPN keys: anyone who has the APK can use his account.
 * Setting [ENABLED] to false ships the app with no preloaded config and changes nothing else;
 * the manual import path still works.
 */
object BundledVpnConfigs {

    const val ENABLED = true

    /** Proton Free configs expire on this date. */
    const val EXPIRY_LABEL = "24 ديسمبر 2027"

    private val byCode = mapOf(
        "CA" to "كندا",
        "JP" to "اليابان",
        "MX" to "المكسيك",
        "NL" to "هولندا",
        "NO" to "النرويج",
        "PL" to "بولندا",
        "RO" to "رومانيا",
        "SG" to "سنغافورة",
        "CH" to "سويسرا",
        "US" to "الولايات المتحدة"
    )

    /** Asset file names look like proton-nl-a2e65b19.conf. */
    fun codeFromFileName(name: String): String? {
        val parts = name.removeSuffix(".conf").split("-")
        if (parts.size < 2) return null
        val code = parts[1].uppercase()
        return if (byCode.containsKey(code)) code else null
    }

    fun labelFor(code: String?): String? = code?.let { byCode[it] }
}
