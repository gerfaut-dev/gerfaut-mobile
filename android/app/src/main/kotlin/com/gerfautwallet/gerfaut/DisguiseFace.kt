package com.gerfautwallet.gerfaut

// The two launcher entries of the app: the faces it can wear.
internal enum class Face {
    WALLET,
    CALCULATOR,
    ;

    val other: Face
        get() = if (this == WALLET) CALCULATOR else WALLET
}

// Which face the app wears, read from the launcher entries the package
// manager has enabled, and which entry to drop when both are. Outside a
// swap exactly one is enabled. Both are while a swap is under way in
// this process, between its two halves, and after a swap was cut short:
// the process ended between the halves, or the second one failed. Kept
// free of Android so the JVM tests can hold it.
internal object DisguiseFace {
    // [swapTo] is the face a swap under way in this process is heading
    // for, [launchedThrough] the entry this task was started through, if
    // it was started through one, and [marked] the face the marker
    // names: the first half of a swap writes the face asked for.
    fun inForce(
        wallet: Boolean,
        calculator: Boolean,
        swapTo: Face?,
        launchedThrough: Face?,
        marked: Face,
    ): Face =
        when {
            // The entry this task came through stays: disabling it would
            // remove the task and close the app the user has just opened.
            // Started some other way, from a widget or a notification,
            // the face the swap cut short was asked for.
            wallet && calculator -> swapTo ?: launchedThrough ?: marked
            calculator -> Face.CALCULATOR
            else -> Face.WALLET
        }

    // The entry to disable so exactly one is left, or null when there is
    // nothing to mend. A swap under way is not interrupted: its second
    // half drops the old entry itself.
    fun toDisable(
        wallet: Boolean,
        calculator: Boolean,
        swapTo: Face?,
        launchedThrough: Face?,
        marked: Face,
    ): Face? =
        if (wallet && calculator && swapTo == null) {
            inForce(wallet, calculator, swapTo, launchedThrough, marked).other
        } else {
            null
        }
}
