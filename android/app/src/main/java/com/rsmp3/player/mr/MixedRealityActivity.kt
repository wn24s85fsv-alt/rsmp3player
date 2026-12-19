package com.rsmp3.player.mr

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.os.Bundle
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import com.meta.spatial.compose.ComposeFeature
import com.meta.spatial.compose.composePanel
import com.meta.spatial.core.Entity
import com.meta.spatial.core.Pose
import com.meta.spatial.core.Quaternion
import com.meta.spatial.core.SpatialFeature
import com.meta.spatial.core.SystemBase
import com.meta.spatial.core.Vector3
import com.meta.spatial.runtime.LayerConfig
import com.meta.spatial.runtime.ReferenceSpace
import com.meta.spatial.toolkit.AppSystemActivity
import com.meta.spatial.toolkit.Grabbable
import com.meta.spatial.toolkit.GrabbableType
import com.meta.spatial.toolkit.PanelRegistration
import com.meta.spatial.toolkit.PlayerBodyAttachmentSystem
import com.meta.spatial.toolkit.Transform
import com.meta.spatial.toolkit.createPanelEntity
import com.meta.spatial.vr.LocomotionSystem
import com.meta.spatial.vr.VRFeature
import com.rsmp3.player.MainActivity
import com.rsmp3.player.R
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.player.PlayerScreen
import com.rsmp3.player.ui.theme.RSTheme

/**
 * Mixed-reality mode (Meta Spatial SDK): the player floats in your room with passthrough around it.
 * The panel has no background, so only the cover, text and buttons are visible. Grab its edge with
 * the controller or a pinch to move it. The back arrow goes back to the normal window.
 *
 * Opened from Settings › Themes. While it runs, Horizon OS hides the other 2D windows (that is how
 * immersive apps work on Quest).
 */
class MixedRealityActivity : AppSystemActivity() {

    private var panel: Entity? = null

    override fun registerFeatures(): List<SpatialFeature> = listOf(VRFeature(this), ComposeFeature())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        PlayerController.connect(applicationContext)
        // no walking around with the stick, and the real room instead of a virtual one
        systemManager.findSystem<LocomotionSystem>().enableLocomotion(false)
        scene.enablePassthrough(true)
        systemManager.registerSystem(PlaceInFront())
    }

    override fun onSceneReady() {
        super.onSceneReady()
        scene.setReferenceSpace(ReferenceSpace.LOCAL_FLOOR)
        panel = Entity.createPanelEntity(
            R.id.mr_player_panel,
            Transform(Pose(Vector3(0f, 1.3f, -1.6f), Quaternion(0f, 180f, 0f))),
            Grabbable(type = GrabbableType.PIVOT_Y, minHeight = 0.5f, maxHeight = 2.5f),
        )
    }

    override fun registerPanels(): List<PanelRegistration> = listOf(
        PanelRegistration(R.id.mr_player_panel) {
            config {
                themeResourceId = R.style.PanelTransparent
                width = 1.6f
                height = 1.0f
                layoutWidthInDp = 1024f
                layoutHeightInDp = 640f
                layerConfig = LayerConfig()
                enableTransparent = true
                includeGlass = false
            }
            composePanel {
                setContent {
                    RSTheme {
                        Box(Modifier.fillMaxSize()) { PlayerScreen(onBack = { backToWindow() }) }
                    }
                }
            }
        },
    )

    /** Leaves mixed reality and opens the normal RSMP3 window in the Quest home. */
    private fun backToWindow() {
        val window = Intent(applicationContext, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val pending = PendingIntent.getActivity(
            applicationContext, 0, window, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val home = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_HOME)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("extra_launch_in_home_pending_intent", pending)
        runCatching { startActivity(home) }.onFailure { startActivity(window) }
        finish()
    }

    /** Once the headset knows where you look, moves the player 1.4 m in front of you, at eye height. */
    private inner class PlaceInFront : SystemBase() {
        private var placed = false

        override fun execute() {
            if (placed) return
            val entity = panel ?: return
            val head = systemManager.tryFindSystem<PlayerBodyAttachmentSystem>()
                ?.tryGetLocalPlayerAvatarBody()?.head ?: return
            val pose = head.tryGetComponent<Transform>()?.transform ?: return
            if (pose == Pose()) return
            val forward = pose.q * Vector3(0f, 0f, 1f)
            val spot = pose.t + forward * 1.4f
            entity.setComponent(
                Transform(Pose(Vector3(spot.x, pose.t.y - 0.1f, spot.z), Quaternion.lookRotationAroundY(forward))),
            )
            placed = true
        }
    }

    companion object {
        fun open(from: Activity) {
            from.startActivity(Intent(from, MixedRealityActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
