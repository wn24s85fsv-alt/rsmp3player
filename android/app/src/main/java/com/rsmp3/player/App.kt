package com.rsmp3.player

import android.app.Application
import com.rsmp3.player.data.CloudSync
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.feature.empire.PropertyStore
import com.rsmp3.player.feature.quests.Quests
import com.rsmp3.player.feature.pet.PetStore
import com.rsmp3.player.feature.stats.Stats
import com.rsmp3.player.feature.duel.DuelStore
import com.rsmp3.player.feature.selfbet.SelfBetStore
import com.rsmp3.player.library.Library
import com.rsmp3.player.ui.theme.ThemeStore

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        Stores.init(this)
        Economy.init()
        Quests.init()
        PropertyStore.init()
        PetStore.init()
        Stats.init()
        Library.init(this)
        ThemeStore.init(this)
        DuelStore.init()
        SelfBetStore.init()
        CloudSync.init()
    }
}
