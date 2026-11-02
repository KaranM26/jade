package jade.core

/** OCR boxes rebuilt into lines top to bottom, so a statement row stays one line. Port of OnDeviceText.ocr's grouping. */
object OcrLines {
    data class Box(val text: String, val left: Int, val top: Int, val bottom: Int) { val mid get() = (top + bottom) / 2.0; val height get() = bottom - top }
    fun join(boxes: List<Box>): String {
        val lines = arrayListOf<ArrayList<Box>>()
        for (b in boxes.sortedBy { it.mid }) {
            val first = lines.lastOrNull()?.first()
            if (first != null && Math.abs(first.mid - b.mid) < b.height / 2.0) lines.last().add(b) else lines.add(arrayListOf(b))
        }
        return lines.joinToString("\n") { l -> l.sortedBy { it.left }.joinToString("  ") { it.text } }
    }
}
