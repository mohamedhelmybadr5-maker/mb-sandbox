package com.mohamedbadr.mbsandbox

import android.app.Activity
import android.content.Intent
import android.content.pm.LauncherActivityInfo
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.GridLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupMenu
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity

class HomeActivity : AppCompatActivity() {

    private lateinit var pm: ProfileManager
    private lateinit var lock: LockManager
    private lateinit var grid: GridLayout
    private lateinit var emptyState: View
    private lateinit var subtitle: TextView

    private val reqAdmin = 201
    private val reqProvision = 202
    private val reqPickApk = 203

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_home)
        window.decorView.layoutDirection = View.LAYOUT_DIRECTION_RTL

        pm = ProfileManager(this)
        lock = LockManager(this)
        grid = findViewById(R.id.grid)
        emptyState = findViewById(R.id.emptyState)
        subtitle = findViewById(R.id.tvSubtitle)

        findViewById<View>(R.id.btnSettings).setOnClickListener {
            startActivity(Intent(this, SettingsActivity::class.java))
        }
        findViewById<View>(R.id.fabAdd).setOnClickListener { pickApk() }

        if (lock.hasPin()) {
            findViewById<View>(android.R.id.content).visibility = View.INVISIBLE
            Ui.askPin(this, lock) {
                findViewById<View>(android.R.id.content).visibility = View.VISIBLE
            }
        }
        refresh()
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun refresh() {
        val apps = pm.apps()
        subtitle.text = when {
            !pm.supportsWorkProfile() -> "الجهاز مش بيدعم البيئة المعزولة"
            apps.isEmpty() -> "بيئة معزولة لتطبيقاتك"
            else -> "${apps.size} تطبيق جوه البيئة"
        }

        grid.removeAllViews()
        emptyState.visibility = if (apps.isEmpty()) View.VISIBLE else View.GONE

        val cellWidth = (resources.displayMetrics.widthPixels - dp(40)) / 4
        for (info in apps) {
            val cell = layoutInflater.inflate(R.layout.item_app, grid, false)
            val params = GridLayout.LayoutParams()
            params.width = cellWidth
            params.setGravity(Gravity.CENTER)
            cell.layoutParams = params
            cell.findViewById<TextView>(R.id.label).text = info.label
            val icon = cell.findViewById<ImageView>(R.id.icon)
            try {
                icon.setImageDrawable(launcherIcon(info))
            } catch (e: Exception) {
                icon.setImageResource(R.drawable.ic_apps)
            }
            cell.setOnClickListener {
                val err = pm.launch(info)
                if (err != null) Ui.toast(this, err)
            }
            cell.setOnLongClickListener { showMenu(it, info); true }
            grid.addView(cell)
        }
    }

    private fun launcherIcon(info: LauncherActivityInfo): android.graphics.drawable.Drawable? {
        return try {
            packageManager.getApplicationIcon(info.applicationInfo)
        } catch (e: Exception) {
            try {
                packageManager.defaultActivityIcon
            } catch (e2: Exception) {
                null
            }
        }
    }

    private fun showMenu(anchor: View, info: LauncherActivityInfo) {
        val menu = PopupMenu(this, anchor)
        menu.menu.add(0, 1, 0, "فتح")
        val hidden = pm.isHidden(info.componentName.packageName)
        menu.menu.add(0, 2, 1, if (hidden) "إلغاء التجميد" else "تجميد")
        menu.menu.add(0, 3, 2, "إزالة من البيئة")
        menu.setOnMenuItemClickListener { item ->
            when (item.itemId) {
                1 -> {
                    val err = pm.launch(info)
                    if (err != null) Ui.toast(this, err)
                }
                2 -> freeze(info)
                3 -> confirmRemove(info)
            }
            true
        }
        menu.show()
    }

    private fun freeze(info: LauncherActivityInfo) {
        if (!pm.isProfileOwner()) {
            Ui.toast(this, "التجميد بيتعمل من جوه البيئة — بفتحلك المدير جواها")
            pm.launchSelfInProfile()
            return
        }
        val pkg = info.componentName.packageName
        val hiding = !pm.isHidden(pkg)
        val err = pm.setHidden(pkg, hiding)
        if (err != null) Ui.toast(this, err) else {
            if (hiding) pm.rememberFrozen(pkg, info.label.toString()) else pm.forgetFrozen(pkg)
            refresh()
        }
    }

    private fun confirmRemove(info: LauncherActivityInfo) {
        val pkg = info.componentName.packageName
        if (!pm.isProfileOwner()) {
            Ui.toast(this, "الإزالة بتتم من جوه البيئة — بفتحلك المدير جواها")
            pm.launchSelfInProfile()
            return
        }
        android.app.AlertDialog.Builder(this)
            .setTitle("إزالة ${info.label}")
            .setMessage("هيتشال من البيئة المعزولة هو وبياناته. باقي التطبيقات وحاجاتك الشخصية مش هتتأثر.")
            .setNegativeButton("إلغاء", null)
            .setPositiveButton("إزالة") { _, _ ->
                val err = pm.uninstallFromProfile(pkg)
                if (err != null) Ui.toast(this, err) else {
                    Ui.toast(this, "اتشال")
                    refresh()
                }
            }
            .show()
    }

    private fun pickApk() {
        if (!pm.hasWorkProfile()) {
            Ui.toast(this, "فعّل البيئة الأول من الإعدادات")
            return
        }
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/vnd.android.package-archive"
        }
        startActivityForResult(i, reqPickApk)
    }

    private fun installIntoProfile(uri: Uri) {
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(intent)
            Ui.toast(this, "لو فتح تثبيت جوه البروفايل التاني كمّل من هناك")
        } catch (e: Exception) {
            android.app.AlertDialog.Builder(this)
                .setTitle("التثبيت من هنا مش مضمون")
                .setMessage(
                    "أندرويد بيمنع تمرير APK من البروفايل الشخصي للبيئة من غير صلاحية نظام. " +
                        "الطريق اللي بيشتغل: افتح متجر Play اللي جوه البيئة (عليه علامة الشنطة) ونزّل التطبيق من هناك."
                )
                .setPositiveButton("تمام", null)
                .show()
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == reqPickApk && resultCode == Activity.RESULT_OK && data?.data != null) {
            installIntoProfile(data.data!!)
        }
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()
}
