-- 企业营业执照图片：仅企业端维护并用于认证审核，不对外展示。
-- Execute this migration before deploying the new backend JAR.
ALTER TABLE t_cmp
  ADD COLUMN cmp_business_license_url VARCHAR(255) NULL COMMENT '营业执照图片地址' AFTER cmp_logo_url;
