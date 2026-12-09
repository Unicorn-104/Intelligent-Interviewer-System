package com.ruoyi.enterprise.mapper;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import org.mybatis.spring.SqlSessionFactoryBean;
import org.mybatis.spring.SqlSessionTemplate;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 题库筛选与缺解析计数的 SQL 口径验证（H2 MySQL 兼容模式，仅覆盖查询）。
 */
class ExamQuestionScopeMapperTest
{
    private static final long COMPANY_ID = 1L;

    @Test
    void countsMissingAnalysisInTheSameFilteredScopeAsTheList() throws Exception
    {
        JdbcDataSource source = new JdbcDataSource();
        source.setURL("jdbc:h2:mem:exam_question_scope;MODE=MySQL;DB_CLOSE_DELAY=-1");
        JdbcTemplate jdbc = new JdbcTemplate(source);
        jdbc.execute("create table t_exam_question("
                + "eqs_id bigint primary key, eqs_type tinyint, eqs_difficulty tinyint, "
                + "eqs_company_id bigint, eqs_skill_tag varchar(100), eqs_content varchar(255), "
                + "eqs_analysis text)");
        jdbc.update("insert into t_exam_question values"
                + "(1,1,1,null,'java','平台 Java 无解析',null),"
                + "(2,1,2,null,'java','平台 Java 有解析','ok'),"
                + "(3,2,1,null,'sql','平台 SQL 空白解析','  '),"
                + "(4,1,1,1,'java','企业 Java 无解析',null),"
                + "(5,2,2,1,'sql','企业 SQL 有解析','ok'),"
                + "(6,1,1,2,'java','其他企业无解析',null)");

        SqlSessionFactoryBean factory = new SqlSessionFactoryBean();
        factory.setDataSource(source);
        factory.setMapperLocations(new ClassPathResource("mapper/enterprise/ExamMapper.xml"));
        ExamMapper mapper = new SqlSessionTemplate(factory.getObject()).getMapper(ExamMapper.class);

        assertEquals(2, mapper.countQuestionMissingAnalysis(null, null, null, null, "platform", COMPANY_ID));
        assertEquals(1, mapper.countQuestionMissingAnalysis(null, null, null, null, "enterprise", COMPANY_ID));
        assertEquals(3, mapper.countQuestionMissingAnalysis(null, null, null, null, null, COMPANY_ID));
        assertEquals(2, mapper.countQuestionMissingAnalysis(1, null, null, null, null, COMPANY_ID));
        assertEquals(3, mapper.countQuestionMissingAnalysis(null, 1, null, null, null, COMPANY_ID));
        assertEquals(1, mapper.countQuestionMissingAnalysis(null, null, null, "SQL", null, COMPANY_ID));
        assertEquals(2, mapper.countQuestionMissingAnalysis(null, null, "java", null, null, COMPANY_ID));
    }
}
