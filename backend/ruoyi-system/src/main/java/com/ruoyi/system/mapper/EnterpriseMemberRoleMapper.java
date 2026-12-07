package com.ruoyi.system.mapper;

import java.util.List;
import java.util.Map;
import org.apache.ibatis.annotations.Param;

public interface EnterpriseMemberRoleMapper
{
    Long companyForUser(@Param("userId") Long userId);
    Long lockCompany(@Param("companyId") Long companyId);
    int isManager(@Param("companyId") Long companyId, @Param("userId") Long userId);
    Long lockMember(@Param("companyId") Long companyId, @Param("userId") Long userId);
    int activeCompanies(@Param("userId") Long userId);
    int managerCount(@Param("companyId") Long companyId);
    Long baseRole(@Param("userId") Long userId);
    List<Map<String, Object>> roles(@Param("companyId") Long companyId);
    Map<String, Object> role(@Param("companyId") Long companyId, @Param("id") Long id);
    int insertRole(Map<String, Object> role);
    int deleteRole(@Param("companyId") Long companyId, @Param("id") Long id);
    int assignmentsExcept(@Param("companyId") Long companyId, @Param("id") Long id, @Param("userId") Long userId);
    int clearAssignment(@Param("companyId") Long companyId, @Param("userId") Long userId);
    int assign(@Param("companyId") Long companyId, @Param("userId") Long userId, @Param("id") Long id);
    int clearBaseRoles(@Param("userId") Long userId);
    int assignBaseRole(@Param("userId") Long userId, @Param("roleId") Long roleId);
}
