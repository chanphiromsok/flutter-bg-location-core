package com.core.bg_location

import android.content.Context
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.startup.Initializer
import com.core.bglocation.BgEngine

/**
 * Starts the native engine with the process, before Flutter (and Dart) exist.
 *
 * This is the rule that matters most for a wrapper: after a reboot, a geofence exit or a push the
 * system relaunches the app with no UI. If the engine were only initialised when Dart asks for it,
 * tracking would never resume. `init(context, null)` keeps the saved config.
 */
class BgLocationInitializer : Initializer<Unit> {
    override fun create(context: Context) {
        val engine = BgEngine.ensureInit(context)
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) = engine.setForeground(true)
            override fun onStop(owner: LifecycleOwner) = engine.setForeground(false)
        })
    }

    override fun dependencies(): List<Class<out Initializer<*>>> = emptyList()
}
