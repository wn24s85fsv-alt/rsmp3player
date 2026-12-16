package com.rsmp3.player

import android.app.Application
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.feature.duel.DuelStore
import com.rsmp3.player.feature.selfbet.SelfBetStore
import com.rsmp3.player.library.Library

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        Stores.init(this)
        Economy.init()
        Library.init(this)
        DuelStore.init()
        SelfBetStore.init()
    }
}
