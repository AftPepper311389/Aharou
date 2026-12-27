package com.aharou.feature.settings.presentation.component

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.aharou.core.util.ExternalUrlPolicy

/**
 * Opens a validated external HTTP(S) URL in the user's browser.
 *
 * Kept independent from APK update code so repository, license, and plugin links
 * continue working when the in-app updater is not part of the application.
 */
fun openUrl(context: Context, url: String) {
    if (!ExternalUrlPolicy.isSafeExternalUrl(url)) return
    runCatching {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }
}
