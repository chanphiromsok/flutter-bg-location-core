package com.core.bg_location

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

internal class WireTest {
    @Test
    fun floatsAreWidenedBecauseTheStandardCodecHasNoFloat() {
        val cfg = mapOf(
            "stationaryRadius" to 30f,
            "headers" to mapOf("X" to "1"),
            "nested" to mapOf("ratio" to 0.5f, "list" to listOf(1f, "a", null)),
        )
        @Suppress("UNCHECKED_CAST")
        val out = Wire.sanitize(cfg) as Map<String, Any?>
        assertEquals(30.0, out["stationaryRadius"])
        assertEquals(mapOf("X" to "1"), out["headers"])
        assertEquals(mapOf("ratio" to 0.5, "list" to listOf(1.0, "a", null)), out["nested"])
    }

    @Test
    fun nullMapKeysAreDropped() {
        val m = mapOf<Any?, Any?>(null to 1, "k" to 2f)
        @Suppress("UNCHECKED_CAST")
        assertEquals(mapOf("k" to 2.0), Wire.sanitize(m) as Map<String, Any?>)
    }

    @Test
    fun anIncomingDartMapKeepsNullsSoTheyCanResetKeys() {
        val engineMap = Wire.toEngineMap(mapOf("method" to null, "persist" to true))
        assertEquals(setOf<String?>("method", "persist"), engineMap.keys)
        assertNull(engineMap["method"])
    }
}
