package com.rrgmc.classapptriage.updates

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class InstallSourceTest {
    @Test
    fun onlyGooglePlayIsGooglePlay() {
        assertTrue(InstallSource.isGooglePlay("com.android.vending"))
        for (other in listOf(null, "", "com.google.android.packageinstaller", "com.android.shell", "com.android.vending.other")) {
            assertFalse(InstallSource.isGooglePlay(other))
        }
    }
}
