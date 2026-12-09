-- Roll back the E-App multi-city field width.
-- IMPORTANT: MySQL will reject this change when any cmp_city value is longer than 50
-- (strict mode), so existing multi-city data is not silently truncated.
-- Delete or shorten those values before running this script.
ALTER TABLE t_cmp
  MODIFY COLUMN cmp_city VARCHAR(50) NULL COMMENT '所在城市',
  DROP INDEX idx_cmp_industry_city,
  ADD INDEX idx_cmp_industry_city (cmp_industry, cmp_city);
