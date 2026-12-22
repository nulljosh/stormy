package com.nulljosh.weather

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The same cases as ios/Tests/WeatherTests.swift. */
class WeatherTest {
    @Test
    fun symbols() {
        assertEquals(95, MetNorway.code("heavyrainshowersandthunder_night"))
        assertEquals(68, MetNorway.code("lightsleet"))
        assertEquals(0, MetNorway.code("clearsky_polartwilight"))
        assertEquals(85, MetNorway.code("lightsnowshowers_day"))
        assertNull(MetNorway.code(null))
    }

    @Test
    fun words() {
        assertEquals("Thunderstorm", Sky.label(95))
        assertEquals("Unknown", Sky.label(-1))
        assertEquals("High", uvLabel(7.0))
        assertEquals("E", compass(90.0))
        assertEquals("N", compass(359.0))
    }
}
