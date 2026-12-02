package com.gerfautwallet.gerfaut

// How far Android holds the app back in the background, as the settings
// say it: "restricted", "rare" or "none".
//
// The standby bucket the app sits in right now says nothing from the
// settings screen: an app on screen is always in the active bucket. What
// counts is the bucket Android puts it in once the user goes away, which
// is where the periodic check runs. That one is read from the app's own
// bucket changes (UsageStatsManager.queryEventsForSelf, no permission):
// the last one that is not the active bucket.
object BackgroundHold {
    // UsageStatsManager.STANDBY_BUCKET_*, as Android numbers them.
    private const val ACTIVE = 10
    private const val RARE = 40
    private const val RESTRICTED = 45

    // [restricted]: the user restricted the app's battery use.
    // [changes]: the buckets Android moved the app to, oldest first.
    // [current]: the bucket now, for when no change was kept (then the
    // app has stayed where it is since well before the window read).
    fun of(restricted: Boolean, changes: List<Int>, current: Int, restrictedBucket: Boolean): String {
        if (restricted) return "restricted"
        val away = changes.lastOrNull { it > ACTIVE } ?: current
        return when {
            restrictedBucket && away >= RESTRICTED -> "restricted"
            away >= RARE -> "rare"
            else -> "none"
        }
    }
}
