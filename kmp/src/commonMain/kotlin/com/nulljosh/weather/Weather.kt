package com.nulljosh.weather

import kotlin.math.roundToInt

// The same rules as ios/App/MetNorway.swift and ios/App/Model.swift; keep them alike.

object MetNorway {
    private val names = mapOf("clearsky" to 0, "fair" to 1, "partlycloudy" to 2, "cloudy" to 3, "fog" to 45)

    /** Their picture names ("lightrainshowers_day") as the WMO numbers the sky is drawn from. */
    fun code(symbol: String?): Int? {
        val name = symbol?.substringBefore('_') ?: return null
        val heavy = name.startsWith("heavy")
        val light = name.startsWith("light")
        return when {
            "thunder" in name -> 95
            "sleet" in name -> if (light) 68 else 69
            "snowshowers" in name -> if (light) 85 else 86
            "snow" in name -> if (light) 71 else if (heavy) 75 else 73
            "rainshowers" in name -> if (light) 80 else if (heavy) 82 else 81
            "rain" in name -> if (light) 61 else if (heavy) 65 else 63
            else -> names[name]
        }
    }
}

object Sky {
    fun label(code: Int): String = when (code) {
        0 -> "Clear"
        1 -> "Mostly clear"
        2 -> "Partly cloudy"
        3 -> "Overcast"
        45, 48 -> "Fog"
        51 -> "Light drizzle"
        53 -> "Drizzle"
        55 -> "Heavy drizzle"
        56, 57 -> "Freezing drizzle"
        61 -> "Light rain"
        63 -> "Rain"
        65 -> "Heavy rain"
        66, 67 -> "Freezing rain"
        68 -> "Light sleet"
        69 -> "Sleet"
        71 -> "Light snow"
        73 -> "Snow"
        75 -> "Heavy snow"
        77 -> "Snow grains"
        80, 81 -> "Showers"
        82 -> "Heavy showers"
        85, 86 -> "Snow showers"
        95 -> "Thunderstorm"
        96, 99 -> "Thunderstorm, hail"
        else -> "Unknown"
    }
}

fun uvLabel(v: Double): String = when {
    v < 3 -> "Low"
    v < 6 -> "Moderate"
    v < 8 -> "High"
    v < 11 -> "Very high"
    else -> "Extreme"
}

fun compass(deg: Double): String =
    listOf("N", "NE", "E", "SE", "S", "SW", "W", "NW")[(deg / 45).roundToInt() % 8]
