package com.rsmp3.player

import android.app.Application
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.feature.empire.PropertyStore
import com.rsmp3.player.feature.quests.Quests
import com.rsmp3.player.library.Library

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        Stores.init(this)
        Economy.init()
        Quests.init()
        PropertyStore.init()
        Library.init(this)
    }
}
