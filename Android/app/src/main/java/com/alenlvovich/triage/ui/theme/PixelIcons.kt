package com.alenlvovich.triage.ui.theme

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material.icons.outlined.DesktopWindows
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.MonitorHeart
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.unit.dp

/**
 * The tab icons for the pixel-era themes (Phosphor, Macintosh, Windows 95): 12×12 bitmaps drawn square-edged,
 * the way a CRT terminal or System 7 would have drawn them. Same grids as PixelIcons.swift on the iPhone.
 */
object PixelIcons {
    val grids: Map<String, List<String>> = mapOf(
        "home" to listOf(
            ".....##.....",
            "....####....",
            "...##..##...",
            "..##....##..",
            ".##......##.",
            "############",
            ".#........#.",
            ".#.##..##.#.",
            ".#.##..##.#.",
            ".#........#.",
            ".#...##...#.",
            ".##########."),
        "heart" to listOf(
            "............",
            ".###....###.",
            "#####..#####",
            "############",
            "############",
            "############",
            ".##########.",
            "..########..",
            "...######...",
            "....####....",
            ".....##.....",
            "............"),
        "files" to listOf(
            "............",
            "####........",
            "#..#####....",
            "#.......####",
            "############",
            "#..........#",
            "#..........#",
            "#..........#",
            "#..........#",
            "#..........#",
            "############",
            "............"),
        "remote" to listOf(
            "############",
            "#..........#",
            "#.##.......#",
            "#.##.......#",
            "#..........#",
            "#..........#",
            "#..........#",
            "############",
            ".....##.....",
            ".....##.....",
            "...######...",
            "............"),
        "tools" to listOf(
            "............",
            "....####....",
            "....#..#....",
            "############",
            "#..........#",
            "#....##....#",
            "#####..#####",
            "#..........#",
            "#..........#",
            "#..........#",
            "############",
            "............"),
        "settings" to listOf(
            ".....##.....",
            "..#..##..#..",
            ".##########.",
            "..###..###..",
            ".##......##.",
            "####....####",
            "####....####",
            ".##......##.",
            "..###..###..",
            ".##########.",
            "..#..##..#..",
            ".....##....."),
        "help" to listOf(
            "...######...",
            "..##....##..",
            "..##....##..",
            "........##..",
            ".......##...",
            "......##....",
            ".....##.....",
            ".....##.....",
            "............",
            ".....##.....",
            ".....##.....",
            "............"),
    )

    private val cache = mutableMapOf<String, ImageVector>()

    fun vector(id: String): ImageVector? = cache[id] ?: grids[id]?.let { g ->
        ImageVector.Builder("pixel.$id", 24.dp, 24.dp, 12f, 12f).apply {
            path(fill = SolidColor(Color.Black)) {
                g.forEachIndexed { y, row ->
                    row.forEachIndexed { x, ch ->
                        if (ch == '#') { moveTo(x.toFloat(), y.toFloat()); lineTo(x + 1f, y.toFloat()); lineTo(x + 1f, y + 1f); lineTo(x.toFloat(), y + 1f); close() }
                    }
                }
            }
        }.build().also { cache[id] = it }
    }

    /** Thin outlines for the drawn-by-hand looks (Linux, Braun). */
    val outline: Map<String, ImageVector> = mapOf(
        "home" to Icons.Outlined.Home, "heart" to Icons.Outlined.MonitorHeart, "files" to Icons.Outlined.Folder,
        "remote" to Icons.Outlined.DesktopWindows, "tools" to Icons.Outlined.Build, "settings" to Icons.Outlined.Settings,
        "help" to Icons.AutoMirrored.Outlined.HelpOutline,
    )
}

/** The icon for a tab in the theme's era: pixels for the CRT and the early Macs and PCs, outlines for Linux and Braun. */
fun Palette.tabIcon(id: String, modern: ImageVector): ImageVector = when (this.id) {
    "phosphor", "mac1bit", "win95" -> PixelIcons.vector(id) ?: modern
    "gnome", "braun" -> PixelIcons.outline[id] ?: modern
    else -> modern
}
