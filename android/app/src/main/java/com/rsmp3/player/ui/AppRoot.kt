package com.rsmp3.player.ui

import android.net.Uri
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.rsmp3.player.feature.stats.StatsScreen
import com.rsmp3.player.feature.stats.WrappedScreen
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.update.UpdateBanner
import com.rsmp3.player.ui.games.GameRegistry
import com.rsmp3.player.ui.games.GamesHub
import com.rsmp3.player.ui.home.HomeScreen
import com.rsmp3.player.ui.home.PlaylistScreen
import com.rsmp3.player.ui.player.MiniPlayer
import com.rsmp3.player.ui.player.PlayerScreen
import com.rsmp3.player.ui.settings.SettingsScreen
import com.rsmp3.player.ui.player.cover
import com.rsmp3.player.ui.theme.ThemeBackground
import com.rsmp3.player.ui.theme.ThemeStore
import com.rsmp3.player.ui.theme.RSTheme

/** Every screen of the app. Add a route here for a new top-level screen. */
object Routes {
    const val HOME = "home"
    const val PLAYLIST = "playlist/{name}"
    const val PLAYER = "player"
    const val GAMES = "games"
    const val GAME = "game/{id}"
    const val SETTINGS = "settings"
    const val STATS = "stats"
    const val WRAPPED = "wrapped"

    fun playlist(name: String) = "playlist/${Uri.encode(name)}"
    fun game(id: String) = "game/${Uri.encode(id)}"
}

@Composable
fun AppRoot() {
    RSTheme {
        val nav = rememberNavController()
        val now by PlayerController.state.collectAsState()
        val route = nav.currentBackStackEntryAsState().value?.destination?.route
        // the mini player shows on the music screens, not over games or the full player
        val showMini = now.key != null && (route == Routes.HOME || route == Routes.PLAYLIST)
        LaunchedEffect(now.artworkData, now.artworkUri, ThemeStore.autoGlass) { ThemeStore.updateCoverTint(now.cover()) }
        Box(Modifier.fillMaxSize()) {
            ThemeBackground(now.cover())
            Box(Modifier.fillMaxSize().safeDrawingPadding()) {
                Column(Modifier.fillMaxSize()) {
                    Box(Modifier.weight(1f)) { AppNav(nav) }
                    if (showMini) MiniPlayer(onOpen = { nav.navigate(Routes.PLAYER) })
                }
                EconomyOverlay()
                UpdateBanner()
            }
        }
    }
}

@Composable
private fun AppNav(nav: NavHostController) {
    val back: () -> Unit = { nav.popBackStack() }
    NavHost(nav, startDestination = Routes.HOME) {
        composable(Routes.HOME) {
            HomeScreen(
                openPlaylist = { nav.navigate(Routes.playlist(it)) },
                openGames = { nav.navigate(Routes.GAMES) },
                openSettings = { nav.navigate(Routes.SETTINGS) },
                openWallet = { nav.navigate(Routes.game("wallet")) },
                openStats = { nav.navigate(Routes.STATS) },
                openWrapped = { nav.navigate(Routes.WRAPPED) },
            )
        }
        composable(Routes.PLAYLIST) { entry ->
            val name = entry.arguments?.getString("name")?.let(Uri::decode) ?: ""
            PlaylistScreen(name, onBack = back, openPlayer = { nav.navigate(Routes.PLAYER) })
        }
        composable(Routes.PLAYER) { PlayerScreen(onBack = back) }
        composable(Routes.GAMES) { GamesHub(onBack = back, open = { nav.navigate(Routes.game(it)) }) }
        composable(Routes.GAME) { entry ->
            val id = entry.arguments?.getString("id")?.let(Uri::decode) ?: ""
            val game = GameRegistry.find(id)
            if (game == null) LaunchedEffect(id) { back() } else game.screen(back)
        }
        composable(Routes.SETTINGS) { SettingsScreen(onBack = back) }
        composable(Routes.STATS) { StatsScreen(onBack = back, openPlayer = { nav.navigate(Routes.PLAYER) }) }
        composable(Routes.WRAPPED) { WrappedScreen(onClose = back) }
    }
}
