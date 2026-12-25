package com.mohamedbadr.mbsandbox

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import java.io.File

class SettingsActivity : AppCompatActivity() {

    private lateinit var pm: ProfileManager
    private lateinit var vpn: VpnManager
    private lateinit var lock: LockManager

    private lateinit var tvProfileState: TextView
    private lateinit var tvAppCount: TextView
    private lateinit var tvVpnState: TextView
    private lateinit var tvLockState: TextView
    private lateinit var vpnContainer: LinearLayout

    private val reqAdmin = 301
    private val reqProvision = 302
    private val reqPickApk = 303
    private val reqVpnConsent = 304
    private val reqPickConf = 305

    private var pendingConf: File? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_settings)
        window.decorView.layoutDirection = View.LAYOUT_DIRECTION_RTL

        pm = ProfileManager(this)
        vpn = VpnManager(this)
        lock = LockManager(this)
        vpn.installBundled()

        tvProfileState = findViewById(R.id.tvProfileState)
        tvAppCount = findViewById(R.id.tvAppCount)
        tvVpnState = findViewById(R.id.tvVpnState)
        tvLockState = findViewById(R.id.tvLockState)
        vpnContainer = findViewById(R.id.vpnContainer)

        findViewById<View>(R.id.btnBack).setOnClickListener { finish() }
        findViewById<View>(R.id.btnSetup).setOnClickListener { setup() }
        findViewById<View>(R.id.btnInstall).setOnClickListener { pickApk() }
        findViewById<View>(R.id.btnVpnImport).setOnClickListener { pickConf() }
        findViewById<View>(R.id.btnVpnSettings).setOnClickListener {
            startActivity(Intent(Settings.ACTION_VPN_SETTINGS))
        }
        findViewById<View>(R.id.btnLock).setOnClickListener {
            Ui.askNewPin(this, lock) { refresh() }
        }
        findViewById<View>(R.id.btnWipe).setOnClickListener { confirmWipe() }
        findViewById<View>(R.id.rowPhone).setOnClickListener {
            Ui.dialNumber(this, "01040982518")
        }
        refresh()
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun refresh() {
        val owner = pm.isProfileOwner()
        val hasProfile = pm.hasWorkProfile()
        tvProfileState.text = when {
            !pm.supportsWorkProfile() -> "الجهاز مش بيدعم البيئة المعزولة"
            owner -> "جاهزة، والتطبيق ده هو اللي بيديرها."
            hasProfile -> "موجودة على الجهاز، بس مش التطبيق ده اللي بيديرها."
            pm.isAdminActive() -> "صلاحية الإدارة مفعّلة. باقي خطوة: إنشاء البيئة."
            else -> "مش متجهزة."
        }
        val setupBtn = findViewById<com.google.android.material.button.MaterialButton>(R.id.btnSetup)
        when {
            owner -> { setupBtn.text = "البيئة شغالة"; setupBtn.isEnabled = false }
            hasProfile -> { setupBtn.text = "إدارة البيئة من جواها"; setupBtn.isEnabled = true }
            else -> { setupBtn.text = "تفعيل البيئة"; setupBtn.isEnabled = true }
        }

        tvAppCount.text = if (hasProfile) "${pm.apps().size} تطبيق جوه البيئة" else "مفيش بيئة لسه"
        tvLockState.text = if (lock.hasPin()) "مفعّل — رمز بيتطلب كل مرة" else "مش مفعّل"
        tvVpnState.text = buildString {
            append(if (vpn.isUp()) "متصل" else "متوقف")
            val configs = vpn.configs()
            append(" · ")
            append(if (configs.isEmpty()) "مفيش ملفات" else "${configs.size} دولة")
            append("\nتنتهي في ${BundledVpnConfigs.EXPIRY_LABEL}. المفاتيح بتاعتك: أي حد ياخد نسخة من التطبيق يقدر يستخدم حسابك.")
        }

        val frozen = pm.frozenApps()
        val frozenContainer = findViewById<LinearLayout>(R.id.frozenContainer)
        val frozenEmpty = findViewById<TextView>(R.id.tvFrozenEmpty)
        frozenContainer.removeAllViews()
        frozenEmpty.visibility = if (frozen.isEmpty()) View.VISIBLE else View.GONE
        for ((frozenPkg, frozenLabel) in frozen) {
            val row = LinearLayout(this)
            row.orientation = LinearLayout.HORIZONTAL
            row.gravity = Gravity.CENTER_VERTICAL
            row.setPadding(0, 6, 0, 6)
            val label = TextView(this)
            label.text = frozenLabel
            label.setTextColor(0xFFE7EBF0.toInt())
            label.textSize = 14f
            label.layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            row.addView(label)
            val restore = com.google.android.material.button.MaterialButton(this)
            restore.text = "إلغاء التجميد"
            restore.textSize = 12f
            restore.minWidth = 0
            restore.backgroundTintList = android.content.res.ColorStateList.valueOf(0x00000000)
            restore.setTextColor(0xFFA8C7FA.toInt())
            restore.setPadding(20, 8, 20, 8)
            restore.setOnClickListener {
                if (!pm.isProfileOwner()) {
                    Ui.toast(this, "افتح المدير جوه البيئة من الإعدادات")
                    return@setOnClickListener
                }
                val err = pm.setHidden(frozenPkg, false)
                if (err != null) Ui.toast(this, err) else {
                    pm.forgetFrozen(frozenPkg)
                    Ui.toast(this, "اتفك")
                    refresh()
                }
            }
            row.addView(restore)
            frozenContainer.addView(row)
        }

        vpnContainer.removeAllViews()
        for (f in vpn.configs()) addVpnRow(f)
    }

    private fun addVpnRow(file: File) {
        val row = LinearLayout(this)
        row.orientation = LinearLayout.HORIZONTAL
        row.gravity = Gravity.CENTER_VERTICAL
        row.setPadding(0, 6, 0, 6)

        val name = TextView(this)
        name.text = vpn.countryOf(file)
        name.setTextColor(0xFFE7EBF0.toInt())
        name.textSize = 14f
        name.layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        row.addView(name)

        val connect = com.google.android.material.button.MaterialButton(this)
        connect.text = if (vpn.isUp()) "فصل" else "اتصال"
        connect.textSize = 12f
        connect.minWidth = 0
        connect.backgroundTintList = android.content.res.ColorStateList.valueOf(0x00000000)
        connect.setTextColor(0xFFA8C7FA.toInt())
        connect.setPadding(20, 8, 20, 8)
        connect.setOnClickListener {
            if (vpn.isUp()) {
                val err = vpn.disconnect()
                if (err != null) Ui.toast(this, err)
                refresh()
            } else {
                val consent = vpn.vpnConsentIntent()
                if (consent != null) {
                    pendingConf = file
                    startActivityForResult(consent, reqVpnConsent)
                } else doConnect(file)
            }
        }
        row.addView(connect)
        vpnContainer.addView(row)
    }

    private fun doConnect(file: File) {
        vpn.disconnect()
        val err = vpn.connect(file)
        if (err != null) Ui.toast(this, err) else Ui.toast(this, "متصل — الترافيك بيمر من النفق")
        refresh()
    }

    private fun setup() {
        if (!pm.supportsWorkProfile()) {
            Ui.toast(this, "جهازك مش بيدعم البيئة المعزولة")
            return
        }
        if (pm.isProfileOwner()) return
        if (pm.hasWorkProfile()) {
            val err = pm.launchSelfInProfile()
            if (err != null) Ui.toast(this, err)
            return
        }
        // Go straight to provisioning: the system activates the admin as part of creating the
        // profile. Requesting device admin first and then provisioning makes Android answer
        // "Can't set up device", because the app is already an active admin in the primary user.
        if (!pm.isProvisioningAllowed()) {
            AlertDialog.Builder(this)
                .setTitle("مش قادر أنشئ البيئة")
                .setMessage("فيه بيئة عمل موجودة بالفعل على الجهاز. امسحها من الإعدادات ← الحسابات وجرّب تاني.")
                .setPositiveButton("تمام", null)
                .show()
            return
        }
        try {
            startActivityForResult(pm.provisioningIntent(), reqProvision)
        } catch (e: Exception) {
            Ui.toast(this, "فتح شاشة التجهيز فشل: ${e.message}")
        }
    }

    private fun confirmWipe() {
        if (!pm.hasWorkProfile()) {
            Ui.toast(this, "مفيش بيئة معزولة")
            return
        }
        if (!pm.isProfileOwner()) {
            Ui.toast(this, "المسح بيتم من جوه البيئة — بفتحلك المدير جواها")
            pm.launchSelfInProfile()
            return
        }
        AlertDialog.Builder(this)
            .setTitle("مسح البيئة بالكامل")
            .setMessage("كل التطبيقات والبيانات جوه البيئة هتتمسح. مفيش رجوع. حاجاتك الشخصية مش هتتأثر.")
            .setNegativeButton("إلغاء", null)
            .setPositiveButton("امسح") { _, _ ->
                val err = pm.wipe()
                if (err != null) Ui.toast(this, err) else Ui.toast(this, "اتمسحت")
                refresh()
            }
            .show()
    }

    private fun pickApk() {
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/vnd.android.package-archive"
        }
        startActivityForResult(i, reqPickApk)
    }

    private fun pickConf() {
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        startActivityForResult(i, reqPickConf)
    }

    private fun importConf(uri: Uri) {
        try {
            val name = queryDisplayName(uri) ?: "config.conf"
            val tmp = File(cacheDir, if (name.endsWith(".conf")) name else "$name.conf")
            contentResolver.openInputStream(uri)?.use { input -> tmp.outputStream().use { input.copyTo(it) } }
            val err = vpn.importConfig(tmp)
            if (err != null) Ui.toast(this, err) else Ui.toast(this, "اتستورد")
        } catch (e: Exception) {
            Ui.toast(this, "الاستيراد فشل: ${e.message}")
        }
        refresh()
    }

    private fun queryDisplayName(uri: Uri): String? = try {
        contentResolver.query(uri, null, null, null, null)?.use { c ->
            val idx = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
            if (c.moveToFirst() && idx >= 0) c.getString(idx) else null
        }
    } catch (e: Exception) {
        null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            reqAdmin -> if (resultCode == Activity.RESULT_OK) {
                Ui.toast(this, "صلاحية الإدارة اتفعّلت")
                setup()
            } else Ui.toast(this, "من غير الصلاحية مفيش بيئة معزولة")
            reqProvision -> refresh()
            reqPickApk -> if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                try {
                    startActivity(intent)
                } catch (e: Exception) {
                    Ui.toast(this, "التثبيت من هنا مش مضمون — استخدم Play جوه البيئة")
                }
            }
            reqPickConf -> if (resultCode == Activity.RESULT_OK && data?.data != null) importConf(data.data!!)
            reqVpnConsent -> if (resultCode == Activity.RESULT_OK) pendingConf?.let { doConnect(it) }
        }
    }
}
