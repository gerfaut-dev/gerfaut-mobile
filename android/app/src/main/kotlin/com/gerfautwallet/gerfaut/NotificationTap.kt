package com.gerfautwallet.gerfaut

// The one thing a release build keeps from the intent that starts the
// activity: the wallet a tap on a transaction notice names. The
// notifications plugin sets the action and the extra; anything else an
// intent carries is dropped before the embedding or a plugin sees it.
object NotificationTap {
    // What the notifications plugin puts on the intent of a tap on one
    // of its notices, and the one extra of it the app reads.
    const val ACTION = "SELECT_NOTIFICATION"
    const val PAYLOAD = "payload"

    // A wallet id as the core hands them out, a UUID, with room for any
    // id of letters, digits and hyphens a vault may carry.
    private val WALLET_ID = Regex("[0-9A-Za-z-]{1,64}")

    // The wallet id to put back on the intent, or null. [payload] reads
    // the extra, and only under the plugin's action. Reading one extra
    // unparcels them all, and an unknown class in a forged intent throws
    // there: that is no tap.
    fun kept(action: String?, payload: () -> String?): String? {
        if (action != ACTION) return null
        val wallet = try {
            payload()
        } catch (_: RuntimeException) {
            null
        }
        return wallet?.takeIf { WALLET_ID.matches(it) }
    }
}
