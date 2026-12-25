package com.mohamedbadr.mbsandbox

import android.app.Application
import android.os.Build
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.os.LocaleListCompat
import com.google.android.material.color.DynamicColors

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        // The app is Arabic: make the whole app RTL instead of flipping individual views.
        AppCompatDelegate.setApplicationLocales(LocaleListCompat.forLanguageTags("ar"))

        // Take the phone's own palette on Android 12+; the XML theme is the neutral fallback below that.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            DynamicColors.applyToActivitiesIfAvailable(this)
        }
    }
}
