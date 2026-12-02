package com.ruoyi.enterprise.mapper;

import static org.junit.jupiter.api.Assertions.*;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.mybatis.spring.SqlSessionFactoryBean;
import org.mybatis.spring.SqlSessionTemplate;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.transaction.support.TransactionTemplate;
import com.ruoyi.enterprise.service.EnterpriseHomeService;

/** Opt-in SQL verification against an existing schema; executes SELECTs only. */
@EnabledIfEnvironmentVariable(named = "RECRUIT_HOME_MYSQL_SMOKE", matches = "true")
class EnterpriseHomeMysqlTest
{
    @Test void readsRealSchemaWithoutMutatingBusinessRecords() throws Exception
    {
        DriverManagerDataSource source = new DriverManagerDataSource();
        source.setDriverClassName("com.mysql.cj.jdbc.Driver");
        source.setUrl(System.getenv("RECRUIT_HOME_DB_URL"));
        source.setUsername(System.getenv("RECRUIT_HOME_DB_USER"));
        source.setPassword(System.getenv("RECRUIT_HOME_DB_PASSWORD"));
        JdbcTemplate jdbc = new JdbcTemplate(source);
        SqlSessionFactoryBean factory = new SqlSessionFactoryBean();
        factory.setDataSource(source);
        factory.setMapperLocations(new ClassPathResource("mapper/enterprise/EnterpriseHomeMapper.xml"));
        EnterpriseHomeMapper mapper = new SqlSessionTemplate(factory.getObject()).getMapper(EnterpriseHomeMapper.class);
        EnterpriseHomeService service = new EnterpriseHomeService(mapper);
        TransactionTemplate transaction = new TransactionTemplate(new DataSourceTransactionManager(source));
        transaction.setReadOnly(true);
        transaction.executeWithoutResult(status -> {
            List<Long> users = jdbc.queryForList("select b.bnd_user_id from t_cmp_binding b join t_cmp c on c.cmp_id=b.bnd_company_id where b.bnd_status=1 and c.cmp_status=1 order by b.bnd_id limit 1", Long.class);
            assertFalse(users.isEmpty(), "A bound enterprise test account is required");
            Long user = users.get(0);
            var home = service.home(user);
            assertEquals("Asia/Shanghai", home.timezone());
            assertTrue(home.stats().applications().count() >= 0);
            assertTrue(home.briefs().size() <= 3);
            var first = service.activities(user, null, 2);
            assertTrue(first.items().size() <= 2);
            if (first.nextCursor() != null)
            {
                var next = service.activities(user, first.nextCursor(), 2);
                assertTrue(next.items().stream().noneMatch(row -> first.items().stream().anyMatch(old -> old.id().equals(row.id()))));
            }
            status.setRollbackOnly();
        });
    }
}
