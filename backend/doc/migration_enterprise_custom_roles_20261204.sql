-- Run before deploying the custom-role backend. No business rows or global roles are modified.
CREATE TABLE IF NOT EXISTS t_cmp_custom_role (
  role_id BIGINT NOT NULL AUTO_INCREMENT,
  company_id BIGINT NOT NULL,
  role_name VARCHAR(40) NOT NULL,
  base_role_id BIGINT NOT NULL DEFAULT 103,
  created_by BIGINT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (role_id),
  UNIQUE KEY uk_cmp_custom_role_name (company_id, role_name),
  UNIQUE KEY uk_cmp_custom_role_scope (company_id, role_id),
  CONSTRAINT chk_cmp_custom_role_base CHECK (base_role_id = 103)
) ENGINE=InnoDB AUTO_INCREMENT=1000 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS t_cmp_member_custom_role (
  company_id BIGINT NOT NULL,
  user_id BIGINT NOT NULL,
  role_id BIGINT NOT NULL,
  PRIMARY KEY (company_id, user_id),
  KEY idx_cmp_custom_role_members (company_id, role_id),
  CONSTRAINT fk_cmp_member_custom_role FOREIGN KEY (company_id, role_id)
    REFERENCES t_cmp_custom_role(company_id, role_id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
