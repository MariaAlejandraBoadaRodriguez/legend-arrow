package com.mariaalejandraboada.legendarrow.ads.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class ConsentJsonTest {
    @Test fun carriesTcfPurposeOneAndGdprFlag() {
        val o = JSONObject(ConsentJson.build(3, true, true, 1, "0111"))
        assertEquals(1, o.getInt("gdpr_applies"))
        assertEquals("0", o.getString("tcf_purpose_1"))
        assertEquals(true, o.getBoolean("privacy_options_required"))
    }

    @Test fun absentTcfValues() {
        val o = JSONObject(ConsentJson.build(1, true, false))
        assertEquals(-1, o.getInt("gdpr_applies"))
        assertEquals("", o.getString("tcf_purpose_1"))
    }
}
