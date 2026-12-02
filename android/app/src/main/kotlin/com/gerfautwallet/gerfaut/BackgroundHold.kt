package com.gerfautwallet.gerfaut

// How far Android holds the app back in the background, as the settings
// say it: "restricted", "rare" or "none".
//
// The standby bucket the app sits in right now says nothing from the
// settings screen: an app on screen is always in the active bucket. What
// counts is the bucket Android puts it in once the user goes away, which
// is where the periodic check runs. That one is read from the app's own
// bucket changes (UsageStatsManager.queryEventsForSelf, no permission):
// the last one that is not the active bucket. Android logs a change only
// when the bucket moves, and keeps its events for a few days: the last
// one found is kept by the app, for when none is left to read.
object BackgroundHold {
    // UsageStatsManager.STANDBY_BUCKET_*, as Android numbers them.
    private const val ACTIVE = 10
    private const val RARE = 40
    private const val RESTRICTED = 45

    // The bucket the app was last put in while away, among [changes]
    // (oldest first), or null when they hold none.
    fun lastAway(changes: List<Int>): Int? = changes.lastOrNull { it > ACTIVE }

    // [restricted]: the user restricted the app's battery use.
    // [changes]: the buckets Android moved the app to, oldest first.
    // [remembered]: the last away bucket found at an earlier reading.
    // [current]: the bucket now, the last resort: from the screen it is
    // the active bucket, which says nothing is held.
    fun of(
        restricted: Boolean,
        changes: List<Int>,
        remembered: Int?,
        current: Int,
        restrictedBucket: Boolean,
    ): String {
        if (restricted) return "restricted"
        val away = lastAway(changes) ?: remembered ?: current
        return when {
            restrictedBucket && away >= RESTRICTED -> "restricted"
            away >= RARE -> "rare"
            else -> "none"
        }
    }
}
