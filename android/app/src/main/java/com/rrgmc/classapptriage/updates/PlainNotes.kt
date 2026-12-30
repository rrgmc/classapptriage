package com.rrgmc.classapptriage.updates

private const val MAX_LENGTH = 20_000

private val heading = Regex("^ {0,3}#{1,6} +", RegexOption.MULTILINE)
private val bullet = Regex("^( *)[-*+] +", RegexOption.MULTILINE)
private val link = Regex("""!?\[([^\[\]]*)]\([^()]*\)""")
private val bold = Regex("""\*\*([^*]+)\*\*""")
private val code = Regex("`([^`]*)`")

/** The notes of a release without the marks of Markdown, as far as our changelog uses them. */
fun plainNotes(markdown: String): String {
    var text = markdown.replace("\r\n", "\n")
    if (text.length > MAX_LENGTH) text = text.take(MAX_LENGTH) + "…"
    return text
        .replace(heading, "")
        .replace(bullet, "$1• ")
        .replace(link, "$1")
        .replace(bold, "$1")
        .replace(code, "$1")
        .trim()
}
