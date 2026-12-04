package com.mariaalejandraboada.legendarrow.ads.core

import org.json.JSONObject

/**
 * Ad settings sent by the game (AdConfig.to_provider_dict() as JSON).
 * Child and unknown audiences always get child-directed, under-age, G-rated
 * requests, whatever the flags say: the safe treatment cannot be switched off
 * by a malformed or tampered config. 0.3.0 ships audience "adult" (13+ only,
 * D-58): flags as sent (default restrictive when missing), rating at most T
 * (D-64). Debug geography and consent reset are test-only (Google test IDs).
 */
data class AdSettings(
    val audience: String,
    val childDirected: Boolean,
    val underAgeOfConsent: Boolean,
    val maxAdContentRating: String,
    val rewardedUnit: String,
    val interstitialUnit: String,
    val test: Boolean,
    val debugGeography: String = "",
    val resetConsent: Boolean = false,
) {
    val restricted: Boolean get() = audience != "adult"

    /** Interstitials are disabled for child/unknown audiences in v1. */
    val interstitialsAllowed: Boolean get() = !restricted

    /** Problems that must stop all ad requests. Empty means usable. */
    fun errors(): List<String> {
        val out = mutableListOf<String>()
        for ((name, id) in listOf("rewarded_unit" to rewardedUnit, "interstitial_unit" to interstitialUnit)) {
            if (!id.startsWith("ca-app-pub-")) out += "$name is not an AdMob unit id"
            if (!test && id.startsWith(TEST_PUBLISHER)) out += "$name is a test id in a non-test config"
        }
        if (audience !in AUDIENCES) out += "unknown audience '$audience'"
        return out
    }

    companion object {
        const val TEST_PUBLISHER = "ca-app-pub-3940256099942544"
        val AUDIENCES = setOf("child", "unknown", "adult")
        val RATINGS = setOf("G", "PG", "T", "MA")
        /** 13+ game: never above Teen, even if a config asks for MA. */
        val ADULT_MAX_RATING = "T"
        val DEBUG_GEOGRAPHIES = setOf("EEA", "OTHER", "US_STATE")

        fun parse(json: String): AdSettings {
            val o = JSONObject(json)
            val audience = o.optString("audience", "unknown").ifEmpty { "unknown" }
            val restricted = audience != "adult"
            val asked = o.optString("max_ad_content_rating", "G").takeIf { it in RATINGS } ?: "G"
            val rating = if (asked == "MA") ADULT_MAX_RATING else asked
            val test = o.optBoolean("test", false)
            val geo = o.optString("debug_geography", "").takeIf { test && it in DEBUG_GEOGRAPHIES } ?: ""
            return AdSettings(
                audience = audience,
                childDirected = restricted || o.optBoolean("child_directed", true),
                underAgeOfConsent = restricted || o.optBoolean("under_age_of_consent", true),
                maxAdContentRating = if (restricted) "G" else rating,
                rewardedUnit = o.optString("rewarded_unit", ""),
                interstitialUnit = o.optString("interstitial_unit", ""),
                test = test,
                debugGeography = geo,
                resetConsent = test && o.optBoolean("reset_consent", false),
            )
        }
    }
}
