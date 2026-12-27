package com.alenlvovich.triage.ui.skin

import androidx.compose.ui.graphics.vector.ImageVector

/**
 * Screens name icons the way Material does; this turns each into the kit's name for the same thing, so every theme draws
 * its own. Material's own drawing stands in for the few the kit doesn't have. Tools pass their id, which is a kit name.
 */
object KitNames {
    private val same = mapOf(
        "Add" to "add", "AddBox" to "add", "AddCircle" to "add", "Apps" to "apps", "Archive" to "archive", "ArrowBack" to "back", "ArrowDropDown" to "down", "ArrowDownward" to "down",
        "ArrowForward" to "forward", "ArrowUpward" to "up", "AudioFile" to "music", "AutoFixHigh" to "autopilot", "Autorenew" to "convert", "BatteryAlert" to "battery",
        "BatteryChargingFull" to "battery", "BatteryStd" to "battery", "Bedtime" to "sleep", "BugReport" to "crashes", "Build" to "tools", "Cancel" to "close", "CheckCircle" to "ok",
        "Check" to "check", "ChevronRight" to "forward", "CleaningServices" to "space", "Close" to "close", "Coffee" to "awake", "Computer" to "computer", "ContentCopy" to "dupes",
        "ContentPaste" to "clips", "CreateNewFolder" to "newfolder", "Dashboard" to "diskmap", "Delete" to "trash", "DeleteSweep" to "space", "Description" to "document",
        "DesktopWindows" to "computer", "DeveloperBoard" to "processor", "Devices" to "computer", "Dns" to "ports", "Download" to "download", "DriveFileMove" to "tidy",
        "DriveFileRenameOutline" to "rename", "Edit" to "rename", "ExpandLess" to "up", "ExpandMore" to "down", "FileCopy" to "dupes", "Folder" to "folder", "Gesture" to "trackpad",
        "GraphicEq" to "sound", "GridView" to "grid", "HealthAndSafety" to "drives", "HelpOutline" to "help", "History" to "history", "Home" to "home", "Image" to "picture",
        "IndeterminateCheckBox" to "uninstall", "Info" to "info", "InsertDriveFile" to "document", "Inventory2" to "archive", "Keyboard" to "keyboard", "KeyboardArrowDown" to "down",
        "KeyboardArrowRight" to "forward", "KeyboardArrowUp" to "up", "Language" to "browsers", "Laptop" to "computer", "LaptopMac" to "computer", "Layers" to "apps", "List" to "list",
        "Lock" to "lock", "Memory" to "memory", "MonitorHeart" to "heart", "MoreHoriz" to "more", "MoreVert" to "more", "Mouse" to "trackpad", "MoveToInbox" to "tidy", "Movie" to "video",
        "MusicNote" to "music", "Notifications" to "alerts", "Palette" to "appearance", "PhoneAndroid" to "phone", "PhotoLibrary" to "picture", "PictureAsPdf" to "pdf",
        "PowerSettingsNew" to "startup", "Public" to "browsers", "Restore" to "undo", "SaveAlt" to "download", "Schedule" to "forgotten", "Search" to "search", "Settings" to "settings",
        "SettingsInputAntenna" to "awake", "Share" to "send", "SmartToy" to "ai", "Smartphone" to "phone", "Speed" to "speedup", "SportsEsports" to "game", "Storage" to "storage",
        "SwapVert" to "network", "SystemUpdate" to "download", "Thermostat" to "sensors", "Timeline" to "history", "Tune" to "filter", "Undo" to "undo", "UploadFile" to "send",
        "Verified" to "plan", "VideoFile" to "video", "Videocam" to "privacy", "ViewModule" to "grid", "Visibility" to "preview", "VolumeUp" to "volume", "Warning" to "warning", "Widgets" to "grid", "Wifi" to "wifi",
    )

    /** "AutoMirrored.Filled.ArrowBack" → "back"; null when the kit has nothing for it. */
    fun of(v: ImageVector): String? = named(v.name)
    fun named(material: String): String? = same[material.substringAfterLast('.')]
    val all: Set<String> get() = same.values.toSet()
}
