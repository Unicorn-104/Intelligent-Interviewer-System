-- Deploy the previous backend first. Export these two tables before running this rollback.
-- Global sys_user_role entries retain the existing 103 permission template.
DROP TABLE IF EXISTS t_cmp_member_custom_role;
DROP TABLE IF EXISTS t_cmp_custom_role;
