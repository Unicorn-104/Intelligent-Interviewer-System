package com.ruoyi.enterprise.service.impl;

import static org.junit.jupiter.api.Assertions.*;

import java.sql.Timestamp;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mybatis.spring.SqlSessionFactoryBean;
import org.mybatis.spring.SqlSessionTemplate;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import com.ruoyi.enterprise.mapper.InterviewScheduleMapper;

/** Isolated synthetic mapper data; does not load application datasource configuration. */
public class InterviewScheduleAvatarMapperTest
{
    private JdbcTemplate jdbc;
    private InterviewScheduleMapper mapper;

    public static String dateFormat(Timestamp value, String pattern)
    {
        return value == null ? null : value.toLocalDateTime().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"));
    }

    @BeforeEach
    void setup() throws Exception
    {
        var ds = new DriverManagerDataSource("jdbc:h2:mem:" + UUID.randomUUID()
                + ";MODE=MySQL;DATABASE_TO_UPPER=false;DB_CLOSE_DELAY=-1", "sa", "");
        jdbc = new JdbcTemplate(ds);
        jdbc.execute("CREATE ALIAS date_format FOR 'com.ruoyi.enterprise.service.impl.InterviewScheduleAvatarMapperTest.dateFormat'");
        for (String sql : List.of(
            "create table sys_user(user_id bigint primary key, nick_name varchar(100), avatar varchar(500))",
            "create table t_tal(tal_id bigint primary key, tal_user_id bigint)",
            "create table t_pos(pos_id bigint primary key, pos_company_id bigint, pos_title varchar(100))",
            "create table t_process_stage(psg_id bigint primary key, psg_name varchar(100), psg_type int)",
            "create table t_int_session(ses_id bigint, ses_appointment_id bigint)",
            "create table t_int_evaluation(evl_session_id bigint, evl_hr_status int)",
            "create table t_app_record(app_id bigint primary key, app_candidate_id bigint, app_position_id bigint, app_status int, app_created_at timestamp)",
            "create table t_sch_appointment(apt_id bigint primary key, apt_candidate_id bigint, apt_position_id bigint, apt_stage_id bigint, apt_stage_name varchar(100), apt_stage_type int, apt_stage_order int, apt_interviewer_id bigint, apt_slot_id bigint, apt_start_time timestamp, apt_end_time timestamp, apt_status int, apt_meeting_url varchar(255), apt_room_id varchar(100))",
            "insert into sys_user values(11,'Synthetic candidate','/profile/storage/avatars/candidate.png'),(12,'No photo',null),(19,'Synthetic interviewer','/profile/interviewer.png')",
            "insert into t_tal values(101,11),(102,12)",
            "insert into t_pos values(7,1,'Synthetic position'),(8,2,'Other company')",
            "insert into t_sch_appointment(apt_id,apt_candidate_id,apt_position_id,apt_interviewer_id,apt_start_time,apt_end_time,apt_status) values(1,101,7,19,'2030-01-02 10:00:00','2030-01-02 11:00:00',0),(2,102,7,19,'2030-01-02 12:00:00','2030-01-02 13:00:00',3),(3,101,8,19,'2030-01-02 14:00:00','2030-01-02 15:00:00',1)"))
        {
            jdbc.execute(sql);
        }
        var factory = new SqlSessionFactoryBean();
        factory.setDataSource(ds);
        factory.setMapperLocations(new ClassPathResource("mapper/enterprise/InterviewScheduleMapper.xml"));
        mapper = new SqlSessionTemplate(factory.getObject()).getMapper(InterviewScheduleMapper.class);
    }

    @Test
    void listAndDetailReturnCandidateAvatarAndKeepCompanyScope()
    {
        var rows = mapper.selectAppointments(1L, null, null, null, null);
        assertEquals(2, rows.size());
        assertEquals("/profile/storage/avatars/candidate.png", rows.get(0).get("candidateAvatar"));
        assertNull(rows.get(1).get("candidateAvatar"));
        assertEquals(rows.get(0).get("candidateAvatar"), mapper.selectAppointmentById(1L).get("candidateAvatar"));
        assertEquals(rows.get(0).get("candidateAvatar"), mapper.selectCandidateAppointments(101L, 7L).get(0).get("candidateAvatar"));
        assertTrue(mapper.selectAppointments(999L, null, null, null, null).isEmpty());
    }

    @Test
    void avatarChangesAreReadFromCandidateAccountInsteadOfAppointmentSnapshot()
    {
        jdbc.update("update sys_user set avatar=? where user_id=11", "/profile/candidate-updated.png");
        assertEquals("/profile/candidate-updated.png", mapper.selectAppointmentById(1L).get("candidateAvatar"));
        jdbc.update("update sys_user set avatar=null where user_id=11");
        assertNull(mapper.selectAppointmentById(1L).get("candidateAvatar"));
    }
}
