package com.ruoyi.enterprise.mapper;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.sql.Timestamp;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import org.mybatis.spring.SqlSessionFactoryBean;
import org.mybatis.spring.SqlSessionTemplate;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 监考总览状态推导的 SQL 片段验证（H2 MySQL 兼容模式，仅覆盖查询）。
 */
class ExamMonitorOverviewMapperTest
{
    private static final long COMPANY_ID = 1L;

    @Test
    void derivesEveryCardStateAndEnforcesCompanyScope() throws Exception
    {
        JdbcDataSource source = new JdbcDataSource();
        source.setURL("jdbc:h2:mem:exam_overview;MODE=MySQL;DB_CLOSE_DELAY=-1");
        JdbcTemplate jdbc = new JdbcTemplate(source);
        jdbc.execute("create table t_pos(pos_id bigint primary key, pos_company_id bigint, pos_title varchar(100))");
        jdbc.execute("create table t_exam_paper(epa_id bigint primary key, epa_name varchar(100), epa_duration_min int)");
        jdbc.execute("create table t_exam_schedule(esd_id bigint primary key, esd_position_id bigint, esd_paper_id bigint, "
                + "esd_start_at timestamp, esd_end_at timestamp, esd_status int, esd_force_dual_camera int)");
        jdbc.execute("create table t_exam_schedule_candidate(esc_id bigint primary key, esc_schedule_id bigint, "
                + "esc_application_id bigint, esc_candidate_id bigint, esc_revoked_at timestamp)");
        jdbc.execute("create table t_tal(tal_id bigint primary key, tal_user_id bigint)");
        jdbc.execute("create table sys_user(user_id bigint primary key, nick_name varchar(100))");
        jdbc.execute("create table t_exam_record(erc_id bigint primary key, erc_schedule_id bigint, "
                + "erc_candidate_id bigint, erc_status int, erc_start_at timestamp, erc_total_score decimal(5,2), "
                + "erc_screen_share_status int, erc_recording_status int)");
        jdbc.execute("create table t_exam_monitor(emt_record_id bigint, emt_sub_status int, emt_last_heartbeat_at timestamp)");
        jdbc.execute("create table t_exam_violation(evl_record_id bigint)");

        LocalDateTime now = LocalDateTime.now();
        jdbc.update("insert into t_pos values(1,1,'Java工程师'),(2,1,'测试工程师'),(3,2,'其他企业岗位')");
        jdbc.update("insert into t_exam_paper values(1,'Java笔试卷',60),(2,'测试卷',60)");
        jdbc.update("insert into t_exam_schedule values"
                + "(101,1,1,?,?,1,0),"     // 进行中
                + "(102,2,2,?,?,0,0),"     // 未开始
                + "(103,1,1,?,?,2,0),"     // 场次结束且无记录 -> 缺考
                + "(104,1,1,?,?,3,0),"     // 已取消
                + "(105,1,1,?,?,1,1),"     // 进行中但已超过截止 -> overdue
                + "(106,3,1,?,?,1,0),"     // 其他企业，应被过滤
                + "(107,2,2,?,?,0,0),"     // 分配已撤销，应被过滤
                + "(108,1,1,?,?,2,0),"     // 已交卷
                + "(109,2,2,?,?,2,0)",     // 缺考（记录状态3）
                Timestamp.valueOf(now.minusMinutes(10)), Timestamp.valueOf(now.plusHours(2)),
                Timestamp.valueOf(now.plusDays(1)), Timestamp.valueOf(now.plusDays(1).plusHours(1)),
                Timestamp.valueOf(now.minusHours(3)), Timestamp.valueOf(now.minusHours(1)),
                Timestamp.valueOf(now.minusMinutes(5)), Timestamp.valueOf(now.plusHours(1)),
                Timestamp.valueOf(now.minusHours(4)), Timestamp.valueOf(now.plusHours(2)),
                Timestamp.valueOf(now.plusHours(3)), Timestamp.valueOf(now.plusHours(4)),
                Timestamp.valueOf(now.plusDays(2)), Timestamp.valueOf(now.plusDays(2).plusHours(1)),
                Timestamp.valueOf(now.minusDays(2)), Timestamp.valueOf(now.minusDays(1)),
                Timestamp.valueOf(now.minusDays(2)), Timestamp.valueOf(now.minusDays(1)));

        for (long i = 11; i <= 19; i++)
        {
            jdbc.update("insert into t_tal values(?,?)", i, 100 + i);
        }
        jdbc.update("insert into sys_user values(111,'张三'),(112,'Bob'),(113,'Carol'),(114,'Dave'),"
                + "(115,'Eve'),(116,'Frank'),(117,'Grace'),(118,'Henry'),(119,'Ivy')");

        Timestamp revokedAt = Timestamp.valueOf(now.minusDays(1));
        jdbc.update("insert into t_exam_schedule_candidate values"
                + "(1,101,201,11,null),(2,102,202,12,null),(3,103,203,13,null),(4,104,204,14,null),"
                + "(5,105,205,15,null),(6,106,206,16,null),(7,107,207,17,?),(8,108,208,18,null),"
                + "(9,109,209,19,null)", revokedAt);

        jdbc.update("insert into t_exam_record values"
                + "(5001,101,11,1,?,null,null,null),"                 // 进行中
                + "(5002,105,15,1,?,null,null,null),"                 // 进行中但超时未收口
                + "(5003,108,18,2,?,88.00,null,1),"                   // 已交卷
                + "(5004,109,19,3,null,null,null,null)",              // 缺考
                Timestamp.valueOf(now.minusMinutes(5)),
                Timestamp.valueOf(now.minusHours(3)),
                Timestamp.valueOf(now.minusDays(2)));

        jdbc.update("insert into t_exam_monitor values(5001,1,?)", Timestamp.valueOf(now));
        jdbc.update("insert into t_exam_violation values(5001),(5001)");

        SqlSessionFactoryBean factory = new SqlSessionFactoryBean();
        factory.setDataSource(source);
        factory.setMapperLocations(new ClassPathResource("mapper/enterprise/ExamMonitorMapper.xml"));
        ExamMonitorMapper mapper = new SqlSessionTemplate(factory.getObject()).getMapper(ExamMonitorMapper.class);

        List<Map<String, Object>> rows = lowerKeys(mapper.selectOverview(COMPANY_ID, "all", null));
        assertEquals(7, rows.size(), "其他企业与已撤销分配不进入总览");

        Map<Long, Map<String, Object>> bySchedule = new java.util.HashMap<>();
        for (Map<String, Object> row : rows)
        {
            bySchedule.put(((Number) row.get("scheduleid")).longValue(), row);
        }
        assertEquals("ongoing", bySchedule.get(101L).get("examstate"));
        assertEquals(0, ((Number) bySchedule.get(101L).get("overdue")).intValue());
        assertEquals(2, ((Number) bySchedule.get(101L).get("violationcount")).intValue());
        assertEquals("pending", bySchedule.get(102L).get("examstate"));
        assertEquals("finished", bySchedule.get(103L).get("examstate"));
        assertEquals("cancelled", bySchedule.get(104L).get("examstate"));
        assertEquals("ongoing", bySchedule.get(105L).get("examstate"));
        assertEquals(1, ((Number) bySchedule.get(105L).get("overdue")).intValue());
        assertEquals("finished", bySchedule.get(108L).get("examstate"));
        assertEquals("finished", bySchedule.get(109L).get("examstate"));

        assertEquals(101L, ((Number) rows.get(0).get("scheduleid")).longValue(), "进行中排在最前");
        assertEquals(105L, ((Number) rows.get(1).get("scheduleid")).longValue(), "进行中按开始时间降序");
        assertEquals(102L, ((Number) rows.get(2).get("scheduleid")).longValue(), "未开始排在进行中之后");
        assertEquals(104L, ((Number) rows.get(rows.size() - 1).get("scheduleid")).longValue(), "已取消排在最后");

        List<Map<String, Object>> pending = lowerKeys(mapper.selectOverview(COMPANY_ID, "pending", null));
        assertEquals(1, pending.size());
        assertEquals(102L, ((Number) pending.get(0).get("scheduleid")).longValue());

        List<Map<String, Object>> byKeyword = lowerKeys(mapper.selectOverview(COMPANY_ID, "all", "Bob"));
        assertEquals(1, byKeyword.size());
        assertEquals(12L, ((Number) byKeyword.get(0).get("talid")).longValue());
        assertEquals(202L, ((Number) byKeyword.get(0).get("applicationid")).longValue());
        assertTrue(byKeyword.get(0).get("papername").toString().contains("测试卷"));
    }

    /** H2 会把未加引号的别名转成大写，这里统一键名以便断言 */
    private static List<Map<String, Object>> lowerKeys(List<Map<String, Object>> rows)
    {
        List<Map<String, Object>> result = new java.util.ArrayList<>();
        for (Map<String, Object> row : rows)
        {
            Map<String, Object> normalized = new java.util.LinkedHashMap<>();
            row.forEach((key, value) -> normalized.put(key.toLowerCase(java.util.Locale.ROOT), value));
            result.add(normalized);
        }
        return result;
    }
}
