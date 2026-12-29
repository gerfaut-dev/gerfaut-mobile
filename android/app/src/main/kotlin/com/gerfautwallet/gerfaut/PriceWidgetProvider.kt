package com.gerfautwallet.gerfaut

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Bundle
import android.text.TextPaint
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.ceil

// The bitcoin price in the currency chosen in the app, the change over
// a day when the source gives one, and when the quote was fetched.
// No wallet data comes near this widget.
class PriceWidgetProvider : GerfautWidgetProvider() {

    override fun render(
        context: Context,
        data: SharedPreferences,
        options: Bundle,
    ): RemoteViews {
        // An earlier version kept a credit beside a price whose source
        // asked for one. The widget has no line for it anymore, so that
        // price goes, until the app writes another.
        val credited = data.contains("price.credit")
        fun kept(key: String) = if (credited) null else data.getString(key, null)

        val change = kept("price.change")
        val asOf = kept("price.asOf")
        return RemoteViews(context.packageName, R.layout.widget_price).apply {
            opensApp(context)
            line(
                context,
                R.id.price_figure,
                kept("price.figure") ?: context.getString(R.string.widget_placeholder),
            )
            line(context, R.id.price_change, change)
            line(
                context,
                R.id.price_as_of,
                asOf?.let { asOfLine(context, it, kept("price.asOfNarrow"), change, innerWidthDp(options)) },
            )
            setViewVisibility(
                R.id.price_footer,
                if (PriceWidgetFit.footer(grantedHeight(options))) View.VISIBLE else View.GONE,
            )
        }
    }

    // The width the card leaves its lines, in dp, at the smallest the
    // launcher may draw it, the portrait width on a phone; null when it
    // has not said, as in the picker preview.
    private fun innerWidthDp(options: Bundle): Float? {
        val widthDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        return if (widthDp <= 0) null else (widthDp - 2 * PriceWidgetFit.PADDING_DP).toFloat()
    }

    // The as-of line the app wrote, or its narrow form when the full one
    // would not fit: "as of Oct 03, 09:41" takes about 100dp, and the
    // widget at its narrowest leaves 82. Measured as widget_price.xml
    // draws it rather than against a threshold, so the text size the
    // reader chose counts; an unknown width keeps the full line.
    private fun asOfLine(
        context: Context,
        full: String,
        narrow: String?,
        change: String?,
        inside: Float?,
    ): String {
        if (narrow == null || inside == null) return full
        // The change sits before the time on the same line.
        val before = change?.let {
            smallTextWidthDp(context, it) + PriceWidgetFit.CHANGE_MARGIN_DP
        } ?: 0f
        return if (smallTextWidthDp(context, full) <= inside - before) full else narrow
    }

    // How wide the footer draws a text, in dp, at the text size the
    // reader chose.
    private fun smallTextWidthDp(context: Context, text: String): Float {
        val metrics = context.resources.displayMetrics
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_SP,
                PriceWidgetFit.SMALL_TEXT_SP,
                metrics,
            )
            typeface = Typeface.create("sans-serif", Typeface.NORMAL)
            fontFeatureSettings = "'tnum'"
        }
        return ceil(paint.measureText(text)) / metrics.density
    }
}

// What of the price widget fits, kept apart from Android so a test can
// hold it to real launcher sizes.
internal object PriceWidgetFit {
    // As widget_price.xml lays out its lines: the size of the footer,
    // the card's side padding, the margin after the change.
    const val SMALL_TEXT_SP = 12f
    const val PADDING_DP = 14
    const val CHANGE_MARGIN_DP = 8f

    // A single cell has room for the title and the figure, and the time
    // comes back with the second row. An unknown height, as in the
    // picker preview, keeps every line.
    fun footer(heightDp: Int): Boolean = heightDp <= 0 || heightDp >= 64
}
