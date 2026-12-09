package com.ruoyi.enterprise.mapper;

import static org.junit.jupiter.api.Assertions.*;
import java.time.LocalDateTime;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import org.mybatis.spring.SqlSessionFactoryBean;
import org.mybatis.spring.SqlSessionTemplate;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;

class EnterpriseHomeMapperTest
{
    @Test void isolatesCompaniesCountsActualCreationAndPagesTimestampTies() throws Exception
    {
        JdbcDataSource source = new JdbcDataSource();
        source.setURL("jdbc:h2:mem:home_feed;MODE=MySQL;DB_CLOSE_DELAY=-1;DATABASE_TO_LOWER=TRUE");
        JdbcTemplate jdbc = new JdbcTemplate(source);
        jdbc.execute("create table t_cmp(cmp_id bigint primary key, cmp_status int)");
        jdbc.execute("create table t_cmp_binding(bnd_id bigint, bnd_user_id bigint, bnd_company_id bigint, bnd_status int)");
        jdbc.execute("create table t_pos(pos_id bigint primary key, pos_company_id bigint, pos_title varchar(100), pos_status int, pos_created_at timestamp)");
        jdbc.execute("create table t_app_record(app_id bigint primary key, app_position_id bigint, app_created_at timestamp)");
        jdbc.execute("create table t_sch_appointment(apt_id bigint primary key, apt_position_id bigint, apt_created_at timestamp, apt_start_time timestamp)");
        jdbc.execute("create table t_pos_status_log(psl_id bigint auto_increment primary key, psl_pos_id bigint, psl_from_status int, psl_to_status int, psl_created_at timestamp default current_timestamp, psl_reason varchar(500), psl_operator_id bigint)");
        jdbc.execute("insert into t_cmp values(1,1),(2,1),(3,0)");
        jdbc.execute("insert into t_cmp_binding values(1,10,1,1),(2,11,2,1),(3,12,1,0),(4,13,3,1)");
        jdbc.execute("insert into t_pos values(1,1,'Legacy',1,'2026-12-01 10:00:00'),(2,1,'New',1,'2026-12-01 12:00:00'),(3,2,'Other company',1,'2026-12-02 09:00:00'),(4,1,'Draft',0,'2026-12-02 09:00:00')");
        jdbc.execute("insert into t_pos_status_log(psl_pos_id,psl_to_status,psl_created_at) values(2,1,'2026-12-02 10:00:00'),(2,1,'2026-12-02 11:00:00')");
        jdbc.execute("insert into t_app_record values(1,1,'2026-12-02 12:00:00'),(2,1,'2026-12-02 00:00:00'),(3,3,'2026-12-02 12:00:00'),(4,1,'2026-12-03 00:00:00')");
        jdbc.execute("insert into t_sch_appointment values(1,1,'2026-12-02 12:00:00','2026-12-10 12:00:00'),(2,1,'2026-12-01 12:00:00','2026-12-02 12:00:00')");
        SqlSessionFactoryBean factory = new SqlSessionFactoryBean();
        factory.setDataSource(source);
        factory.setMapperLocations(new ClassPathResource("mapper/enterprise/EnterpriseHomeMapper.xml"),
                new ClassPathResource("mapper/system/EnterpriseJobMapper.xml"));
        EnterpriseHomeMapper mapper = new SqlSessionTemplate(factory.getObject()).getMapper(EnterpriseHomeMapper.class);
        assertEquals(1L, mapper.selectCompanyId(10L));
        assertNull(mapper.selectCompanyId(12L));
        assertNull(mapper.selectCompanyId(13L));
        LocalDateTime start = LocalDateTime.parse("2026-12-02T00:00:00"), end = start.plusDays(1);
        var counts = mapper.countActivities(1L, start, end);
        assertEquals(2L, counts.stream().filter(r -> ((Number) r.get("kind")).intValue() == 1).findFirst().map(r -> ((Number) r.get("eventCount")).longValue()).orElseThrow());
        assertEquals(1L, counts.stream().filter(r -> ((Number) r.get("kind")).intValue() == 2).findFirst().map(r -> ((Number) r.get("eventCount")).longValue()).orElseThrow());
        assertEquals(1L, counts.stream().filter(r -> ((Number) r.get("kind")).intValue() == 3).findFirst().map(r -> ((Number) r.get("eventCount")).longValue()).orElseThrow());
        assertEquals(3, mapper.selectBriefs(1L, start, end).size());
        var first = mapper.selectActivities(1L, start, end, null, null, null, 1).get(0);
        assertEquals(2, first.kind());
        var second = mapper.selectActivities(1L, start, end, first.occurredAt(), first.kind(), first.sourceId(), 1).get(0);
        assertEquals(1, second.kind());
        assertEquals(1L, second.sourceId());
        var publisher = new SqlSessionTemplate(factory.getObject()).getMapper(com.ruoyi.system.mapper.EnterpriseJobMapper.class);
        assertEquals(1, publisher.insertFirstPublishLog(4L, 10L));
        assertEquals(0, publisher.insertFirstPublishLog(4L, 10L));
        assertEquals(0, publisher.insertFirstPublishLog(2L, 10L));
    }
}
