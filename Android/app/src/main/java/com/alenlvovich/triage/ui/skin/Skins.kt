package com.alenlvovich.triage.ui.skin

import com.alenlvovich.triage.ui.skins.apple.AppleSkin
import com.alenlvovich.triage.ui.skins.aqua.AquaSkin
import com.alenlvovich.triage.ui.skins.classic.TriageClassicSkin
import com.alenlvovich.triage.ui.skins.daybook.DaybookSkin
import com.alenlvovich.triage.ui.skins.flip.FlipSkin
import com.alenlvovich.triage.ui.skins.gnome.GnomeSkin
import com.alenlvovich.triage.ui.skins.mac1bit.Mac1BitSkin
import com.alenlvovich.triage.ui.skins.phosphor.PhosphorSkin
import com.alenlvovich.triage.ui.skins.rig.RigSkin
import com.alenlvovich.triage.ui.skins.rpg.RpgSkin
import com.alenlvovich.triage.ui.skins.slumber.SlumberSkin
import com.alenlvovich.triage.ui.skins.ulm.UlmSkin
import com.alenlvovich.triage.ui.skins.vitalos.TriageSkin
import com.alenlvovich.triage.ui.skins.win11.Win11Skin
import com.alenlvovich.triage.ui.skins.win95.Win95Skin
import com.alenlvovich.triage.ui.skins.xp.XpSkin

/**
 * Every theme's skin, by the id people's settings and computers use. All 16 are here already, each in its own folder
 * (ui/skins/<id>/), so building one touches nobody else's files. Made when first worn.
 */
object Skins {
    val triage: Skin by lazy { TriageSkin() }

    private val makers: Map<String, () -> Skin> = linkedMapOf(
        "vitalos" to { triage }, "classic" to { TriageClassicSkin() }, "apple" to { AppleSkin() }, "aqua" to { AquaSkin() }, "win95" to { Win95Skin() }, "xp" to { XpSkin() }, "win11" to { Win11Skin() },
        "mac1bit" to { Mac1BitSkin() }, "gnome" to { GnomeSkin() }, "braun" to { UlmSkin() }, "phosphor" to { PhosphorSkin() },
        "rpg" to { RpgSkin() }, "rig" to { RigSkin() }, "daybook" to { DaybookSkin() }, "flip" to { FlipSkin() }, "slumber" to { SlumberSkin() },
    )
    private val made = HashMap<String, Skin>()

    val ids: List<String> get() = makers.keys.toList()
    /** A theme this version doesn't know (a newer computer's) looks like Triage. */
    fun of(id: String): Skin = synchronized(made) { made.getOrPut(id) { makers[id]?.invoke() ?: triage } }
}
