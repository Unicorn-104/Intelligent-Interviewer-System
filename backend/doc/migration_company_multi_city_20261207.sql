-- Run before deploying the E-App multi-city picker.
-- Expands only the existing company city field; no rows or other columns are changed.
-- cmp_city is part of idx_cmp_industry_city, so the index uses a 500-char prefix.
ALTER TABLE t_cmp
  MODIFY COLUMN cmp_city VARCHAR(1000) NULL COMMENT '所在城市，多个使用顿号分隔',
  DROP INDEX idx_cmp_industry_city,
  ADD INDEX idx_cmp_industry_city (cmp_industry, cmp_city(500));
