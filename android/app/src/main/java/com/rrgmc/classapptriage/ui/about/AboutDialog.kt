package com.rrgmc.classapptriage.ui.about

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.rrgmc.classapptriage.BuildConfig
import com.rrgmc.classapptriage.R

/** Opens the privacy policy in the language of the app. */
@Composable
fun rememberPrivacyPolicyOpener(): () -> Unit {
    val uriHandler = LocalUriHandler.current
    val address = stringResource(R.string.privacy_policy_address)
    // Without a browser there is nothing to open.
    return { runCatching { uriHandler.openUri(address) } }
}

private const val PROJECT_PAGE = "https://github.com/rrgmc/classapptriage#readme"

/** The name and version of the app, and that it is unofficial. */
@Composable
fun AboutDialog(onLicenses: () -> Unit, onClose: () -> Unit) {
    val openPrivacyPolicy = rememberPrivacyPolicyOpener()
    val uriHandler = LocalUriHandler.current
    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(stringResource(R.string.app_name)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.about_version, BuildConfig.VERSION_NAME))
                Text(stringResource(R.string.unofficial))
                Column {
                    TextButton(onClick = openPrivacyPolicy, contentPadding = PaddingValues()) {
                        Text(stringResource(R.string.privacy_policy))
                    }
                    TextButton(onClick = onLicenses, contentPadding = PaddingValues()) {
                        Text(stringResource(R.string.licenses))
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onClose) { Text(stringResource(R.string.close)) } },
        dismissButton = {
            TextButton(
                onClick = {
                    // Without a browser there is nothing to open.
                    runCatching { uriHandler.openUri(PROJECT_PAGE) }
                    onClose()
                },
            ) { Text(stringResource(R.string.about_project)) }
        },
    )
}
