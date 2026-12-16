package com.rsmp3.player

import android.app.Application
import com.rsmp3.player.data.CloudSync
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.library.Library

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        Stores.init(this)
        Economy.init()
        Library.init(this)
        CloudSync.init()
    }
}
