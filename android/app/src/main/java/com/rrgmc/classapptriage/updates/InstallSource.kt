package com.rrgmc.classapptriage.updates

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build

/**
 * Who installed this copy of the app. Google Play lets an app that it installed
 * update only through Google Play, so such a copy does not look on GitHub.
 */
object InstallSource {
    private const val GOOGLE_PLAY = "com.android.vending"

    /** Whether [installer], a package name as Android gives it, is Google Play. */
    fun isGooglePlay(installer: String?): Boolean = installer == GOOGLE_PLAY

    /** Whether Google Play installed or last updated this copy. False when Android does not say. */
    fun isGooglePlay(context: Context): Boolean = isGooglePlay(
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getInstallerPackageName(context.packageName)
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        },
    )
}
