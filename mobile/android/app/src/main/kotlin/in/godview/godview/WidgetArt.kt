package `in`.godview.godview

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import kotlin.math.min
import kotlin.math.roundToInt

class CardRow(val label: String, val value: String, val go: String = "")

// One of the Fees, Attendance, Today's plan and Messages widgets, as the
// widget function fills it in for the person.
class Card(
    val kind: String,
    val title: String = "Godview",
    val big: String = "",
    val unit: String = "", // the word beside the big figure
    val tag: String = "", // the pill at the top right
    val top: String = "", // the newest thing, on a small widget
    val more: String = "", // and how many others
    val who: String = "", // the child, on theirs
    val ring: Double? = null,
    val rows: List<CardRow> = emptyList(),
    val go: String = "home",
    val note: String = "",
    val signedOut: Boolean = false,
) {
    val quiet get() = rows.isEmpty() && note.isNotEmpty() // nothing to count: only the note
    val few get() = big.length < 4 // a count, not an amount
}

// The Godview widget: the child (or school), attendance and one figure.
class Summary(val title: String, val ring: Double?, val figure: CardRow?, val updated: String, val logo: Bitmap? = null)

enum class Size { SMALL, MEDIUM, LARGE }

// Draws the home screen widgets: one large figure each, on cream, blue or
// navy, in the app's own font (a widget's text views can't use it). The
// iPhone's are the same (ios/GodviewWidget/WidgetFaces.swift). Sizes are for
// a widget 170 tall and scale with it.
class WidgetArt(private val medium: Typeface, private val bold: Typeface) {
    companion object {
        private const val LOW = 0.75 // under this, attendance turns from green to amber
        private const val INK = 0xFF0A0E1A.toInt()
        private const val WHITE = 0xFFFFFFFF.toInt()
        private const val NAVY = 0xFF07133A.toInt()
        private var made: WidgetArt? = null

        fun of(context: Context): WidgetArt = made ?: run {
            fun font(name: String) = Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Montserrat-$name.ttf")
            WidgetArt(font("Medium"), font("Bold")).also { made = it }
        }

        fun percent(share: Double?) = if (share == null) "–" else "${(share * 100).roundToInt()}%"

        fun sizeOf(width: Float, height: Float, large: Boolean) = when {
            width / height < 1.4f && !(large && height >= 250 && width >= 210) -> Size.SMALL
            large && height >= 250 -> Size.LARGE
            else -> Size.MEDIUM
        }
    }

    private class Theme(val back: Int, val ink: Int, val rule: Int)
    private val cream = Theme(0xFFFBF3EC.toInt(), INK, 0xFFBFB3B2.toInt())
    private val blue = Theme(0xFF0019F5.toInt(), WHITE, WHITE)
    private val navy = Theme(NAVY, WHITE, 0xFF8F9CC4.toInt())

    // Measured without rounding to pixels, as the canvas is scaled
    private val text = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply { hinting = Paint.HINTING_OFF }
    private val shape = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private lateinit var c: Canvas
    private lateinit var theme: Theme
    private var u = 1f
    private var w = 0f
    private var h = 0f
    private val left get() = 17 * u
    private val right get() = w - 17 * u
    private val top get() = 15 * u
    private val bottom get() = h - 15 * u

    // [width] and [height] in dp; [density] pixels to each.
    private fun start(width: Float, height: Float, density: Float, size: Size, look: Theme): Bitmap {
        val scale = min(density, 1400 / maxOf(width, height)) // a widget's pictures have a size limit
        w = width
        h = height
        theme = look
        u = when (size) {
            Size.SMALL -> min(w, h) / 170
            Size.MEDIUM -> min(w / 338, h / 170)
            Size.LARGE -> min(w / 338, h / 382)
        }
        val out = Bitmap.createBitmap((w * scale).roundToInt().coerceAtLeast(1), (h * scale).roundToInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        c = Canvas(out)
        c.scale(scale, scale)
        shape.style = Paint.Style.FILL
        shape.color = look.back
        c.drawRoundRect(0f, 0f, w, h, 26f, 26f, shape)
        return out
    }

    // One line that shrinks before it's cut short; y is its baseline. Returns its width.
    private fun line(s: String, x: Float, y: Float, size: Float, max: Float, heavy: Boolean = true, color: Int = theme.ink, least: Float = 0.6f, side: Paint.Align = Paint.Align.LEFT): Float {
        text.typeface = if (heavy) bold else medium
        text.textSize = size
        text.color = color
        val room = max.coerceAtLeast(1f)
        val full = text.measureText(s)
        if (full > room) text.textSize = size * maxOf(least, room / full * 0.995f)
        val shown = if (text.measureText(s) > room) TextUtils.ellipsize(s, text, room, TextUtils.TruncateAt.END).toString() else s
        val wide = text.measureText(shown)
        text.textAlign = Paint.Align.LEFT
        c.drawText(shown, when (side) { Paint.Align.LEFT -> x; Paint.Align.CENTER -> x - wide / 2; else -> x - wide }, y, text)
        return wide
    }

    private fun width(s: String, size: Float, heavy: Boolean): Float {
        text.typeface = if (heavy) bold else medium
        text.textSize = size
        return text.measureText(s)
    }

    private fun rule(x1: Float, y1: Float, x2: Float, y2: Float, strong: Boolean = false) {
        shape.style = Paint.Style.STROKE
        shape.strokeCap = Paint.Cap.BUTT
        shape.strokeWidth = if (strong) 1.5f else 1f
        shape.color = theme.rule
        shape.alpha = if (strong) 255 else 178
        c.drawLine(x1, y1, x2, y2, shape)
        shape.alpha = 255
    }

    // A bell, a wallet or a calendar, drawn on a square of 24.
    private fun icon(kind: String, x: Float, middle: Float, size: Float) {
        val p = Path()
        when (kind) {
            "messages" -> {
                p.moveTo(3.5f, 17.5f); p.quadTo(5.8f, 15.5f, 5.8f, 10.5f); p.cubicTo(5.8f, 2.4f, 18.2f, 2.4f, 18.2f, 10.5f); p.quadTo(18.2f, 15.5f, 20.5f, 17.5f); p.close()
                p.moveTo(9.6f, 20.6f); p.quadTo(12f, 22.6f, 14.4f, 20.6f)
                p.moveTo(12f, 4.2f); p.lineTo(12f, 2.6f)
            }
            "fees" -> {
                p.addRoundRect(2.5f, 7.5f, 21.5f, 21f, 3f, 3f, Path.Direction.CW)
                p.moveTo(3.4f, 8f); p.lineTo(15.6f, 3.3f); p.quadTo(17.3f, 2.7f, 17.8f, 4.6f); p.lineTo(18.4f, 7.4f)
                p.addCircle(16.85f, 14.25f, 0.85f, Path.Direction.CW)
            }
            else -> {
                p.addRoundRect(3f, 4.8f, 21f, 21f, 3.4f, 3.4f, Path.Direction.CW)
                p.moveTo(3f, 10.2f); p.lineTo(21f, 10.2f)
                p.moveTo(8f, 2.8f); p.lineTo(8f, 6.6f)
                p.moveTo(16f, 2.8f); p.lineTo(16f, 6.6f)
            }
        }
        p.transform(Matrix().apply { setScale(size / 24, size / 24); postTranslate(x, middle - size / 2) })
        shape.style = Paint.Style.STROKE
        shape.strokeCap = Paint.Cap.ROUND
        shape.strokeJoin = Paint.Join.ROUND
        shape.strokeWidth = size * 0.09f
        shape.color = theme.ink
        c.drawPath(p, shape)
    }

    // The share present, as a thick ring with the percent in it.
    private fun ring(share: Double?, x: Float, y: Float, size: Float) {
        val poor = (share ?: 1.0) < LOW
        val r = size * 0.455f
        shape.style = Paint.Style.STROKE
        shape.strokeCap = Paint.Cap.ROUND
        shape.strokeWidth = size * 0.09f
        shape.color = if (poor) 0xFFF7DDB8.toInt() else 0xFFC3E5D0.toInt()
        c.drawCircle(x, y, r, shape)
        shape.color = if (poor) 0xFFD97A06.toInt() else 0xFF067A3B.toInt()
        if (share != null && share > 0) c.drawArc(RectF(x - r, y - r, x + r, y + r), -90f, (360 * share).toFloat(), false, shape)
        line(percent(share), x, y + size * 0.1f, size * 0.28f, size * 0.72f, side = Paint.Align.CENTER)
    }

    private fun rows(rows: List<CardRow>, most: Int, x: Float, y: Float, k: Float) {
        val each = 27 * k
        for ((i, r) in rows.take(most).withIndex()) {
            if (i > 0) rule(x, y + each * i, right, y + each * i)
            val base = y + each * i + 18 * k
            val room = right - x - 6 * k
            // The shorter one is never cut
            if (r.label.length < r.value.length) {
                val used = line(r.label, x, base, 12.5f * k, room, heavy = false, least = 0.8f)
                line(r.value, right, base, 13 * k, room - used, least = 0.75f, side = Paint.Align.RIGHT)
            } else {
                val used = line(r.value, right, base, 13 * k, room, least = 0.75f, side = Paint.Align.RIGHT)
                line(r.label, x, base, 12.5f * k, room - used, heavy = false, least = 0.8f)
            }
        }
    }

    private fun note(kind: String, title: String, note: String) {
        var x = left
        if (kind.isNotEmpty()) {
            icon(kind, x, top + 10 * u, 19 * u)
            x += 27 * u
        }
        line(title, x, top + 15.5f * u, 15 * u, right - x)
        // The words, from the bottom up
        text.typeface = bold
        text.textSize = 18 * u
        val lines = mutableListOf("")
        for (word in note.split(" ")) {
            val longer = if (lines.last().isEmpty()) word else "${lines.last()} $word"
            if (text.measureText(longer) <= right - left) lines[lines.size - 1] = longer else lines.add(word)
        }
        for ((i, s) in lines.withIndex()) line(s, left, bottom - 4 * u - (lines.size - 1 - i) * 23 * u, 18 * u, right - left)
    }

    fun summary(s: Summary?, width: Float, height: Float, density: Float): Bitmap {
        val size = sizeOf(width, height, false)
        val out = start(width, height, density, size, navy)
        if (s == null) {
            note("", "Godview", "Open Godview to see your day here.")
            return out
        }
        val small = size == Size.SMALL
        val badge = (if (small) 26 else 34) * u
        val head = top + (if (small) 14 else 18) * u
        shape.style = Paint.Style.FILL
        shape.color = if (s.logo != null) WHITE else 0xFFC3E0FC.toInt()
        c.drawCircle(left + badge / 2, head, badge / 2, shape)
        if (s.logo != null) {
            val k = badge * 0.72f / maxOf(s.logo.width, s.logo.height)
            val (lw, lh) = s.logo.width * k to s.logo.height * k
            c.drawBitmap(s.logo, null, RectF(left + (badge - lw) / 2, head - lh / 2, left + (badge + lw) / 2, head + lh / 2), shape)
        } else {
            val letters = s.title.trim().split(Regex("\\s+")).take(2).mapNotNull { it.firstOrNull()?.uppercase() }.joinToString("")
            line(letters, left + badge / 2, head + badge * 0.15f, badge * 0.42f, badge, color = NAVY, side = Paint.Align.CENTER)
        }
        val x = left + badge + 10 * u
        val time = if (small || s.updated.isEmpty()) 0f else line(s.updated, right, head + 4 * u, 11.5f * u, 130 * u, heavy = false, color = 0xE6FFFFFF.toInt(), side = Paint.Align.RIGHT) + 10 * u
        val name = (if (small) 14 else 18) * u
        line(s.title, x, head + name * 0.35f, name, right - x - time, least = 0.75f)
        val under = top + (if (small) 38 else 46) * u
        rule(left, under, right, under, true)
        val mint = if (s.ring == null) WHITE else if (s.ring < LOW) 0xFFFFC56B.toInt() else 0xFFA2FFB6.toInt()
        val f = s.figure
        if (small) {
            val room = right - left
            val y = under + (bottom - under - 93 * u) / 2 // level on a taller widget
            line(percent(s.ring), left, y + 27 * u, 26 * u, room, color = mint, least = 0.5f)
            line("Attendance", left, y + 41 * u, 11.5f * u, room, heavy = false)
            if (f != null) {
                line(f.value, left, y + 76 * u, 26 * u, room, least = 0.5f)
                line(f.label, left, y + 90 * u, 11.5f * u, room, heavy = false)
            }
            return out
        }
        val middle = (under + bottom) / 2 + 3 * u
        val half = if (f == null) right - left else w / 2 - left - 12 * u
        fun part(big: String, label: String, x: Float, color: Int) {
            line(big, x, middle + 6 * u, 44 * u, half, color = color, least = 0.5f, side = Paint.Align.CENTER)
            line(label, x, middle + 28 * u, 15.5f * u, half, heavy = false, side = Paint.Align.CENTER)
        }
        part(percent(s.ring), "Attendance", left + half / 2, mint)
        if (f != null) {
            rule(w / 2, middle - 37 * u, w / 2, middle + 37 * u)
            part(f.value, f.label, right - half / 2, WHITE)
        }
        return out
    }

    fun card(card: Card, width: Float, height: Float, density: Float): Bitmap {
        val size = sizeOf(width, height, card.kind == "plan" || card.kind == "messages")
        val out = start(width, height, density, size, if (card.kind == "messages") blue else cream)
        when {
            card.quiet -> note(if (card.signedOut) "" else card.kind, card.title, card.note)
            card.kind == "attendance" -> attendance(card, size)
            size == Size.SMALL -> small(card)
            else -> list(card, size)
        }
        return out
    }

    // The ring, and the days behind it.
    private fun attendance(card: Card, size: Size) {
        val name = card.who.ifEmpty { card.title }
        val days = if (card.ring == null) "Not marked yet" else "${card.big.replace("/", " of ")} ${card.unit}"
        if (size == Size.SMALL) {
            line(name, w / 2, top + 14.5f * u, 15.5f * u, right - left, side = Paint.Align.CENTER)
            ring(card.ring, w / 2, h / 2 + 1.5f * u, 98 * u)
            line(days, w / 2, bottom - 3 * u, 13.5f * u, right - left, heavy = false, side = Paint.Align.CENTER)
            return
        }
        val x = left + 150 * u
        ring(card.ring, left + 66 * u, h / 2, 132 * u)
        val y = h / 2 - 69 * u
        line(name, x, y + 16 * u, 16.5f * u, right - x)
        line(days, x, y + 35 * u, 13 * u, right - x, heavy = false)
        rows(card.rows, 3, x, y + 50 * u, u)
    }

    // The figure, then the newest thing (or when it's due).
    private fun small(card: Card) {
        val room = right - left
        icon(card.kind, left, top + 10 * u, 19 * u)
        line(card.title, left + 27 * u, top + 15.5f * u, 15 * u, room - 27 * u)
        if (card.kind == "fees") {
            val under = bottom - 27 * u
            val middle = (top + 20 * u + under) / 2
            line(card.big, left, middle + 7 * u, 38 * u, room, least = 0.45f)
            line(card.unit, left, middle + 26 * u, 13.5f * u, room, heavy = false)
            rule(left, under, right, under, true)
            line(card.tag.ifEmpty { card.rows.firstOrNull()?.label ?: "" }, left, bottom - 4 * u, 14.5f * u, room)
            return
        }
        val under = bottom - 45 * u
        val base = (top + 20 * u + under) / 2 + 18 * u
        val used = line(card.big, left, base, 52 * u, room)
        line(card.unit, left + used + 7 * u, base, 19 * u, room - used - 7 * u, least = 0.45f)
        rule(left, under, right, under, true)
        val first = card.rows.firstOrNull()
        line(card.top.ifEmpty { if (first == null) "" else "${first.label} · ${first.value}" }, left, under + 23 * u, 14.5f * u, room, least = 0.75f)
        line(card.more, left, under + 41 * u, 13.5f * u, room, heavy = false)
    }

    // The figure, and what makes it up.
    private fun list(card: Card, size: Size) {
        val head = top + 14 * u
        icon(card.kind, left, head, 24 * u)
        var end = right
        if (card.tag.isNotEmpty()) {
            val wide = width(card.tag, 12 * u, false) + 20 * u
            shape.style = Paint.Style.FILL
            shape.color = 0xFFF6CBA9.toInt()
            c.drawRoundRect(right - wide, head - 12.5f * u, right, head + 12.5f * u, 12.5f * u, 12.5f * u, shape)
            line(card.tag, right - 10 * u, head + 4.2f * u, 12 * u, wide, heavy = false, color = INK, side = Paint.Align.RIGHT)
            end -= wide + 8 * u
        }
        line(card.title, left + 35 * u, head + 6.3f * u, 18 * u, end - left - 35 * u)
        var under = top + 37 * u
        rule(left, under, right, under)
        if (size == Size.LARGE) {
            val used = line(card.big, left, under + 63 * u, 60 * u, right - left)
            line(card.unit, left + used + 10 * u, under + 63 * u, 22 * u, right - left - used - 10 * u)
            under += 85 * u
            rule(left, under, right, under)
            rows(card.rows, 6, left, under + 5 * u, min(1.12f * u, (bottom - under - 5 * u) / 27 / 6))
            return
        }
        val middle = (under + 6 * u + bottom) / 2
        val room = if (card.few) 98 * u else (right - left - 31 * u) / 2
        if (card.few) {
            line(card.big, left, middle + 12 * u, 60 * u, room, least = 0.45f)
            line(card.unit, left, middle + 34 * u, 15 * u, room)
        } else {
            line(card.big, left, middle + 6 * u, 38 * u, room, least = 0.45f)
            line(card.unit, left, middle + 25 * u, 13.5f * u, room, heavy = false)
        }
        val x = left + room + 15 * u
        rule(x, middle - 38 * u, x, middle + 38 * u)
        val shown = min(3, card.rows.size)
        rows(card.rows, 3, x + 16 * u, middle - 13.5f * u * shown, u)
    }
}
