package com.rrgmc.classapptriage.share

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.StyleSpan
import androidx.core.graphics.createBitmap
import androidx.core.graphics.withTranslation
import java.io.File
import kotlin.math.ceil

/** Page size and text size, in the units the page is laid out in. */
class PageSpec(val width: Int, val height: Int, val margin: Int, val textSize: Float) {
    val contentWidth get() = width - 2 * margin

    companion object {
        /** A4, in PDF points. */
        val PDF = PageSpec(595, 842, 48, 11.5f)

        /** A phone screen, drawn at [IMAGE_SCALE] (1080x1920). */
        val IMAGE = PageSpec(360, 640, 20, 15f)
        const val IMAGE_SCALE = 3
    }
}

/**
 * Lays a message out as pages, drawn black on white in any theme. [pictures]
 * come last. Text is split between lines, pictures are never split.
 */
class MessagePages(message: SharedMessage, pictures: List<Bitmap>, private val spec: PageSpec) {
    /** What is drawn on a page, and how far down it reaches. */
    private class Page(var bottom: Float) {
        val items = mutableListOf<(Canvas) -> Unit>()
    }

    private val pages = mutableListOf(Page(spec.margin.toFloat()))
    private val gap = spec.textSize * 0.8f

    init {
        text(message.sender, bold = true)
        text(message.date, scale = 0.85f, color = Color.DKGRAY, space = 0f)
        text(message.title, scale = 1.4f, bold = true)
        rule()
        text(message.body)
        for (r in message.reports) {
            text(r.name, scale = 1.1f, bold = true, space = 2 * gap)
            r.results.forEach { text(boldStart(it.name, ": ${it.displayValue}"), space = gap / 2) }
        }
        // Before the pictures, or a full-page one would leave these lines alone on a last page.
        message.footer.forEachIndexed { i, line ->
            text(line, scale = 0.85f, color = Color.DKGRAY, space = if (i == 0) 2 * gap else gap / 2)
        }
        pictures.forEach(::picture)
    }

    private fun boldStart(start: String, rest: String) = SpannableStringBuilder(start + rest).apply {
        setSpan(StyleSpan(Typeface.BOLD), 0, start.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }

    /** The current page and where the next item starts on it, [space] below the last one. */
    private fun next(space: Float): Pair<Page, Float> {
        val page = pages.last()
        return page to if (page.items.isEmpty()) spec.margin.toFloat() else page.bottom + space
    }

    private fun newPage() {
        pages += Page(spec.margin.toFloat())
    }

    private fun text(
        text: CharSequence,
        scale: Float = 1f,
        bold: Boolean = false,
        color: Int = Color.BLACK,
        space: Float = gap,
    ) {
        if (text.isBlank()) return
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            textSize = spec.textSize * scale
            this.color = color
            linkColor = LINK_COLOR
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, spec.contentWidth)
            .setLineSpacing(0f, 1.15f)
            .build()
        var first = 0
        while (first < layout.lineCount) {
            val (page, y) = next(if (first == 0) space else 0f)
            val top = layout.getLineTop(first)
            val room = spec.height - spec.margin - y
            var end = first
            while (end < layout.lineCount && layout.getLineBottom(end) - top <= room) end++
            if (end == first) {
                if (page.items.isNotEmpty()) {
                    newPage()
                    continue
                }
                end++ // A line taller than a page is cut rather than never placed.
            }
            val bottom = layout.getLineBottom(end - 1)
            page.items += { c ->
                c.withTranslation(spec.margin.toFloat(), y - top) {
                    clipRect(0, top, spec.contentWidth, bottom)
                    layout.draw(this)
                }
            }
            page.bottom = y + bottom - top
            first = end
        }
    }

    private fun picture(bitmap: Bitmap) {
        // Fits the page and is never enlarged beyond one unit per pixel.
        val scale = minOf(
            1f,
            spec.contentWidth.toFloat() / bitmap.width,
            (spec.height - 2f * spec.margin) / bitmap.height,
        )
        val w = bitmap.width * scale
        val h = bitmap.height * scale
        if (next(gap).second + h > spec.height - spec.margin && pages.last().items.isNotEmpty()) newPage()
        val (page, y) = next(gap)
        val left = (spec.width - w) / 2
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        page.items += { it.drawBitmap(bitmap, null, RectF(left, y, left + w, y + h), paint) }
        page.bottom = y + h
    }

    private fun rule() {
        val (page, y) = next(gap)
        if (page.items.isEmpty() || y > spec.height - spec.margin) return
        val paint = Paint().apply { color = Color.LTGRAY; strokeWidth = 1f }
        page.items += { it.drawLine(spec.margin.toFloat(), y, (spec.width - spec.margin).toFloat(), y, paint) }
        page.bottom = y
    }

    /** Writes the pages as one PDF. */
    fun writePdf(file: File) {
        val pdf = PdfDocument()
        try {
            pages.forEachIndexed { i, page ->
                val p = pdf.startPage(PdfDocument.PageInfo.Builder(spec.width, spec.height, i + 1).create())
                page.items.forEach { it(p.canvas) }
                pdf.finishPage(p)
            }
            file.outputStream().use(pdf::writeTo)
        } finally {
            pdf.close()
        }
    }

    /** Writes each page as a JPEG, as tall as its contents; [file] names the page of an index. */
    fun writeImages(scale: Int, file: (index: Int, count: Int) -> File): List<File> = pages.mapIndexed { i, page ->
        val height = ceil(page.bottom + spec.margin).toInt().coerceAtMost(spec.height)
        val bitmap = createBitmap(spec.width * scale, height * scale)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.WHITE)
        canvas.scale(scale.toFloat(), scale.toFloat())
        page.items.forEach { it(canvas) }
        val out = file(i, pages.size)
        out.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        bitmap.recycle()
        out
    }

    private companion object {
        val LINK_COLOR = Color.rgb(0x15, 0x65, 0xC0)
    }
}
