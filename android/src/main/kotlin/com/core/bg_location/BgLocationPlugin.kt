package com.core.bg_location

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.core.bglocation.BgEngine
import com.core.bglocation.callback.BgLocationCallback
import com.core.bglocation.config.Config
import com.core.bglocation.model.EngineState
import com.core.bglocation.model.MotionState
import com.core.bglocation.model.SyncResult
import com.core.bglocation.power.BackgroundPower
import io.flutter.embedding.engine.plugins.FlutterPlugin
import com.core.bglocation.model.LocationRecord as EngineRecord

/**
 * Thin bridge from Dart to [BgEngine]. It forwards calls and events and holds no tracking logic.
 *
 * The engine is already running (see [BgLocationInitializer]); this class only attaches while a Flutter
 * engine exists. With no Dart listener, or after the Flutter engine is gone, events are dropped
 * and tracking carries on natively.
 */
class BgLocationPlugin :
    FlutterPlugin,
    BgLocationHostApi,
    StreamEventsStreamHandler() {
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var sink: PigeonEventSink<BgEvent>? = null

    private fun engine(): BgEngine = BgEngine.ensureInit(context)

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        BgLocationHostApi.setUp(flutterPluginBinding.binaryMessenger, this)
        StreamEventsStreamHandler.register(flutterPluginBinding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        BgLocationHostApi.setUp(binding.binaryMessenger, null)
        sink = null
        engine().setCallback(null)
    }

    // ── events ──

    override fun onListen(p0: Any?, sink: PigeonEventSink<BgEvent>) {
        this.sink = sink
        // Only now: the engine hands over what it kept for a missing listener as soon as it gets a callback.
        engine().setCallback(callback)
    }

    override fun onCancel(p0: Any?) {
        engine().setCallback(null)
        sink = null
    }

    private fun emit(event: BgEvent) {
        // Engine callbacks run on background threads; Flutter wants the main thread.
        main.post { sink?.success(event) }
    }

    private val callback = object : BgLocationCallback {
        override fun onLocation(location: EngineRecord?) {
            location?.let { emit(LocationEvent(Wire.record(it))) }
        }

        override fun onStillFix(location: EngineRecord?) {
            location?.let { emit(StillFixEvent(Wire.record(it))) }
        }

        override fun onStateChange(state: EngineState?) {
            state?.let { emit(StateChangeEvent(it.name)) }
        }

        override fun onActivityChange(activity: MotionState?) {
            activity?.let { emit(ActivityChangeEvent(it.name)) }
        }

        override fun onSync(batch: MutableList<EngineRecord?>?, result: SyncResult?) {
            result?.let { emit(SyncEvent(it.status.toLong(), it.retryable, (batch?.size ?: 0).toLong(), it.responseBody)) }
        }

        override fun onAuthorizationFailed(status: Int) {
            emit(AuthorizationFailedEvent(status.toLong()))
        }

        override fun onLocationServicesChanged(enabled: Boolean) {
            emit(LocationServicesEvent(enabled))
        }

        override fun onNotificationAction(action: String) {
            emit(NotificationActionEvent(action))
        }

        override fun onError(component: String?, error: Exception?) {
            emit(ErrorEvent(component ?: "engine", error?.message ?: error?.toString() ?: "unknown"))
        }
    }

    // ── commands ──

    override fun configure(config: Map<String, Any?>?) {
        val e = engine()
        if (!config.isNullOrEmpty()) e.setConfig(Wire.toEngineMap(config))
    }

    override fun start() = engine().start()

    override fun stop() = engine().stop()

    override fun isEnabled(): Boolean = engine().isEnabled

    override fun getState(): String = engine().getState().name

    override fun setConfig(partial: Map<String, Any?>) = engine().setConfig(Wire.toEngineMap(partial))

    override fun resetConfig() = engine().resetConfig()

    @Suppress("UNCHECKED_CAST")
    override fun getConfig(): Map<String, Any?> = Wire.sanitize(engine().getConfig().asMap()) as Map<String, Any?>

    override fun setAuthTokens(accessToken: String?, refreshToken: String?) = engine().setAuthTokens(accessToken, refreshToken)

    override fun sync() = engine().sync()

    override fun retryFailedUploads(): Long = engine().requeueQuarantined().toLong()

    override fun getLocations(limit: Long, offset: Long): List<LocationRecord> =
        engine().getLocations(limit.toInt(), offset.toInt()).mapNotNull { it?.let(Wire::record) }

    override fun getCount(): Long = engine().count.toLong()

    override fun destroyLocations(): Long = engine().destroyLocations().toLong()

    override fun getOdometer(): Double = engine().odometer

    override fun resetOdometer() = engine().resetOdometer()

    override fun getStationaryAnchor(): StationaryAnchor? =
        engine().getStationaryAnchor()?.takeIf { it.size >= 2 }?.let { StationaryAnchor(it[0], it[1]) }

    override fun setForeground(isForeground: Boolean) = engine().setForeground(isForeground)

    override fun onPermissionsUpdated() = engine().onPermissionsUpdated()

    override fun hasReducedAccuracy(): Boolean = false

    override fun isBackgroundRefreshAvailable(): Boolean = true

    // The battery checks go to [BackgroundPower], which works without starting the engine.

    override fun isIgnoringBatteryOptimizations(): Boolean = BackgroundPower.isIgnoringBatteryOptimizations(context)

    override fun getBackgroundPowerStatus(): BackgroundPowerStatus = BackgroundPower.status(context).let {
        BackgroundPowerStatus(
            ignoringBatteryOptimizations = it.ignoringBatteryOptimizations,
            backgroundRestricted = it.backgroundRestricted,
            standbyBucket = it.standbyBucket.toLong(),
            standbyBucketRestricted = it.standbyBucketRestricted,
            isUnrestricted = it.isUnrestricted,
        )
    }

    override fun getOemPowerGuidance(): OemPowerGuidance =
        BackgroundPower.guidance().let { OemPowerGuidance(it.manufacturerGroup, it.instructions) }

    override fun launchOemPowerSettings(): Boolean = BackgroundPower.launchOemSettings(context)

    override fun getBuildInfo(): EngineBuildInfo = EngineBuildInfo(
        version = BgEngine.buildVersion(),
        commit = BgEngine.buildCommit(),
        commitMessage = BgEngine.buildCommitMessage(),
    )

    /**
     * Opens the system battery-optimisation list. The direct "allow" prompt needs the Play-restricted
     * REQUEST_IGNORE_BATTERY_OPTIMIZATIONS permission, which the engine does not declare, so this screen is used.
     */
    override fun openBatteryOptimizationSettings() {
        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            context.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /**
     * Launches Android's direct one-tap battery exemption dialog when the host app declares
     * `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` and is not already exempt. The plugin itself does
     * not declare the permission so Google Play apps remain compliant.
     */
    override fun requestIgnoreBatteryOptimizations(): Boolean {
        if (BackgroundPower.isIgnoringBatteryOptimizations(context)) return false
        if (context.checkSelfPermission(Manifest.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        val intent = BackgroundPower.requestIgnoreBatteryOptimizationsIntent(context)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            context.startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }
}
