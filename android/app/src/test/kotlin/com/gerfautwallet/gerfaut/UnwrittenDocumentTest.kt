package com.gerfautwallet.gerfaut

import java.io.ByteArrayInputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

// What becomes of the place a save dialog named when nothing is written
// there: the empty document it created goes, a file of the user's stays.
class UnwrittenDocumentTest {
    private var deleted = 0

    private fun discard(open: () -> InputStream?) = UnwrittenDocument.discard(open) { deleted++ }

    @Test
    fun theEmptyDocumentTheDialogCreatedGoes() {
        discard { ByteArrayInputStream(ByteArray(0)) }
        assertEquals(1, deleted)
    }

    @Test
    fun aFileThatWasThereBeforeStays() {
        discard { ByteArrayInputStream(byteArrayOf(0)) }
        assertEquals(0, deleted)
    }

    @Test
    fun oneThatCannotBeReadStays() {
        discard { null }
        discard { throw FileNotFoundException("gone") }
        discard {
            object : InputStream() {
                override fun read(): Int = throw IOException("offline")
            }
        }
        assertEquals(0, deleted)
    }

    @Test
    fun whatWasOpenedIsClosedBeforeTheDocumentGoes() {
        var closed = false
        val stream = object : ByteArrayInputStream(ByteArray(0)) {
            override fun close() {
                closed = true
            }
        }
        UnwrittenDocument.discard({ stream }) { assertTrue(closed) }
        assertTrue(closed)
    }
}
