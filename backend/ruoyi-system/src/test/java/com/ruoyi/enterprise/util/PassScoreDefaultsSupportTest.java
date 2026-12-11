package com.ruoyi.enterprise.util;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import com.ruoyi.common.exception.ServiceException;

class PassScoreDefaultsSupportTest
{
    @Test
    void defaultsUseThirtySeventySeventy()
    {
        Map<String, Integer> defaults = PassScoreDefaultsSupport.defaults();
        assertEquals(30, defaults.get("ai"));
        assertEquals(70, defaults.get("exam"));
        assertEquals(70, defaults.get("interview"));
    }

    @Test
    void parseMergesStoredValuesAndFallsBackPerField()
    {
        Map<String, Integer> values = PassScoreDefaultsSupport.parse(
                "{\"ai\":45,\"exam\":61}");
        assertEquals(45, values.get("ai"));
        assertEquals(61, values.get("exam"));
        assertEquals(70, values.get("interview"));

        Map<String, Integer> broken = PassScoreDefaultsSupport.parse("not-json");
        assertEquals(30, broken.get("ai"));
        assertEquals(70, broken.get("exam"));
        assertEquals(70, broken.get("interview"));
    }

    @Test
    void applyKeepsMissingFieldsAndRejectsOutOfRangeValues()
    {
        Map<String, Integer> current = new LinkedHashMap<>();
        current.put("ai", 30);
        current.put("exam", 70);
        current.put("interview", 65);
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("ai", 40);
        Map<String, Integer> merged = PassScoreDefaultsSupport.apply(current, body);
        assertEquals(40, merged.get("ai"));
        assertEquals(70, merged.get("exam"));
        assertEquals(65, merged.get("interview"));

        Map<String, Object> invalid = new LinkedHashMap<>();
        invalid.put("exam", 101);
        assertThrows(ServiceException.class,
                () -> PassScoreDefaultsSupport.apply(current, invalid));
    }

    @Test
    void categoryLookupOnlyCoversAiExamInterview()
    {
        Map<String, Integer> values = PassScoreDefaultsSupport.defaults();
        assertEquals(30, PassScoreDefaultsSupport.forCategory(values, "ai"));
        assertEquals(70, PassScoreDefaultsSupport.forCategory(values, "exam"));
        assertEquals(70, PassScoreDefaultsSupport.forCategory(values, "interview"));
        assertNull(PassScoreDefaultsSupport.forCategory(values, "practice"));
    }

    @Test
    void toJsonAlwaysWritesAllThreeFields()
    {
        Map<String, Integer> values = new LinkedHashMap<>();
        values.put("ai", 55);
        String json = PassScoreDefaultsSupport.toJson(values);
        Map<String, Integer> restored = PassScoreDefaultsSupport.parse(json);
        assertEquals(55, restored.get("ai"));
        assertEquals(70, restored.get("exam"));
        assertEquals(70, restored.get("interview"));
    }
}
