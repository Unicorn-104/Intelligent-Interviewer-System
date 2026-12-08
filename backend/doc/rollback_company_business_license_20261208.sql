-- 回滚企业营业执照图片字段；会丢失已上传的营业执照地址（文件本身不删除）。
ALTER TABLE t_cmp
  DROP COLUMN cmp_business_license_url;
