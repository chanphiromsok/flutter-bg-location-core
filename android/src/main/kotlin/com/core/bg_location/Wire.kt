package com.core.bg_location

import com.core.bglocation.model.LocationRecord as EngineRecord

/**
 * Pure conversions between the engine's types and what crosses the Flutter channel.
 * Kept free of Android and Flutter classes so they can be unit-tested on the JVM.
 */
internal object Wire {
    /**
     * Flutter's standard codec has no `Float`, and the engine's config holds floats, so widen them.
     * Nested maps and lists are converted recursively; null map keys are dropped.
     */
    fun sanitize(value: Any?): Any? = when (value) {
        is Float -> value.toDouble()
        is Map<*, *> -> value.entries.filter { it.key is String }.associate { it.key as String to sanitize(it.value) }
        is List<*> -> value.map { sanitize(it) }
        else -> value
    }

    /** A Dart map arrives with `String` keys; the engine's `Config.merge` takes nullable keys. */
    fun toEngineMap(map: Map<String, Any?>): MutableMap<String?, Any?> =
        LinkedHashMap<String?, Any?>().also { out -> map.forEach { (k, v) -> out[k] = v } }

    fun record(r: EngineRecord): LocationRecord = LocationRecord(
        uuid = r.uuid,
        latitude = r.latitude,
        longitude = r.longitude,
        accuracy = r.accuracy.toDouble(),
        speed = r.speed.toDouble(),
        bearing = r.bearing.toDouble(),
        altitude = r.altitude,
        timestamp = r.timestamp,
        isMock = r.isMock,
        batteryLevel = r.batteryLevel.toDouble(),
        batteryCharging = r.batteryCharging,
        motionState = r.motionState,
        odometer = r.odometer,
    )
}
