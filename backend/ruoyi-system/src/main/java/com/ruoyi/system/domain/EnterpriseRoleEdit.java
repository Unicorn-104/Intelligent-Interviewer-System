package com.ruoyi.system.domain;

import java.util.List;

/** Atomic role-editor draft: negative IDs identify unsaved custom roles. */
public record EnterpriseRoleEdit(Long roleId, List<NewRole> createRoles, List<Long> deleteRoleIds)
{
    public record NewRole(Long tempId, String name) { }
}
