package com.mariaalejandraboada.legendarrow.ads.core

import org.json.JSONObject

/**
 * Payload of the `consent_info_updated` signal. No identifiers inside.
 * gdpr_applies / tcf_purpose_1 come from the IAB TCF values UMP stores on the
 * device (IABTCF_gdprApplies, first character of IABTCF_PurposeConsents):
 * -1 / "" when absent. They let the game and its tests tell an accepted from a
 * declined GDPR choice; they hold no user identifier.
 */
object ConsentJson {
    fun build(
        status: Int,
        canRequestAds: Boolean,
        privacyOptionsRequired: Boolean,
        gdprApplies: Int = -1,
        purposeConsents: String = "",
    ): String =
        JSONObject()
            .put("status", AdCodes.consentStatus(status))
            .put("can_request_ads", canRequestAds)
            .put("privacy_options_required", privacyOptionsRequired)
            .put("gdpr_applies", gdprApplies)
            .put("tcf_purpose_1", if (purposeConsents.isEmpty()) "" else purposeConsents.substring(0, 1))
            .toString()
}
