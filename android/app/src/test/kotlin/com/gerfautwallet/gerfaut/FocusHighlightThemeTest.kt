package com.gerfautwallet.gerfaut

import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element

// With a keyboard or a D-pad, Android draws its own focus highlight
// around the focused view. Flutter draws the whole app in one view, so
// the system draws a bright frame around the whole screen, in a colour
// the app does not choose, and keeps it until the app closes. The app
// draws its own focus ring on the focused control, so every theme an
// activity starts with turns the system's off, light and dark alike.
class FocusHighlightThemeTest {
    private val res = File("src/main/res")
    private val themes = listOf("LaunchTheme", "NormalTheme")

    private fun stylesFiles(): List<File> =
        res.listFiles { dir -> dir.isDirectory && dir.name.startsWith("values") }
            .orEmpty()
            .map { File(it, "styles.xml") }
            .filter { it.isFile }

    private fun item(file: File, theme: String, name: String): String? {
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file)
        val styles = doc.getElementsByTagName("style")
        for (i in 0 until styles.length) {
            val style = styles.item(i) as Element
            if (style.getAttribute("name") != theme) continue
            val items = style.getElementsByTagName("item")
            for (j in 0 until items.length) {
                val entry = items.item(j) as Element
                if (entry.getAttribute("name") == name) return entry.textContent.trim()
            }
            return null
        }
        return null
    }

    @Test
    fun lightAndDarkThemesAreBothRead() {
        val dirs = stylesFiles().map { it.parentFile!!.name }.toSet()
        assertTrue(dirs.toString(), dirs.containsAll(listOf("values", "values-night")))
    }

    @Test
    fun everyThemeTurnsTheSystemFocusHighlightOff() {
        for (file in stylesFiles()) {
            for (theme in themes) {
                assertEquals(
                    "$theme in ${file.parentFile!!.name}",
                    "false",
                    item(file, theme, "android:defaultFocusHighlightEnabled"),
                )
            }
        }
    }
}
