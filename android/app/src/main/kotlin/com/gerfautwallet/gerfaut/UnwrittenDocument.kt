package com.gerfautwallet.gerfaut

import java.io.InputStream

// The place a save dialog named, when nothing was written there. The
// dialog creates the document before it answers, and an empty file under
// the name of an export would pass for one. But it can also name a file
// the user already had, to replace it: nothing replaced it, so it stays.
object UnwrittenDocument {
    // Calls [delete] if the document [open] reads holds nothing at all.
    // One that cannot be read may hold something, and stays.
    fun discard(open: () -> InputStream?, delete: () -> Unit) {
        val empty = try {
            open()?.use { it.read() == -1 } ?: false
        } catch (_: Exception) {
            false
        }
        if (empty) delete()
    }
}
