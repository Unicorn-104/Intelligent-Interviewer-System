package com.ruoyi.system.service.impl;

import java.util.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.domain.EnterpriseRoleEdit;
import com.ruoyi.system.mapper.EnterpriseMemberRoleMapper;

/** Company-owned role names reuse the existing interviewer permission template. */
@Service
public class EnterpriseMemberRoleService
{
    private static final Map<Long, String> BUILT_INS = Map.of(101L, "管理员", 102L, "HR", 103L, "面试官");
    @Autowired private EnterpriseMemberRoleMapper mapper;

    public Long companyForUser(Long userId)
    {
        Long company = mapper.companyForUser(userId);
        if (company == null) throw new ServiceException("请先完成已审核企业绑定", 403);
        return company;
    }

    public Map<String, Object> catalog(Long companyId, Long actorId)
    {
        if (!Objects.equals(mapper.companyForUser(actorId), companyId)) throw new ServiceException("企业范围无效", 403);
        List<Map<String, Object>> roles = new ArrayList<>();
        for (long id : List.of(101L, 102L, 103L))
            roles.add(Map.of("id", id, "name", BUILT_INS.get(id), "custom", false, "baseRoleId", id, "memberCount", 0));
        for (Map<String, Object> row : mapper.roles(companyId))
        {
            row.put("custom", true);
            roles.add(row);
        }
        return Map.of("roles", roles, "canManage", mapper.isManager(companyId, actorId) > 0);
    }

    @Transactional
    public Map<String, Object> save(Long companyId, Long actorId, Long userId, EnterpriseRoleEdit edit)
    {
        lock(companyId);
        if (mapper.isManager(companyId, actorId) == 0) throw new ServiceException("仅企业管理员可管理角色", 403);
        if (mapper.lockMember(companyId, userId) == null) throw new ServiceException("成员不属于当前企业", 403);
        if (mapper.activeCompanies(userId) != 1) throw new ServiceException("该成员关联多个企业，暂不支持在此调整角色");
        if (edit == null || edit.roleId() == null) throw new ServiceException("请选择角色");
        List<EnterpriseRoleEdit.NewRole> creates = edit.createRoles() == null ? List.of() : edit.createRoles();
        List<Long> deletes = edit.deleteRoleIds() == null ? List.of() : edit.deleteRoleIds();
        if (creates.size() > 50 || deletes.size() > 50) throw new ServiceException("单次最多调整50个角色");
        Set<Long> deleteIds = new LinkedHashSet<>();
        for (Long id : deletes)
        {
            if (id == null || BUILT_INS.containsKey(id) || !deleteIds.add(id) || mapper.role(companyId, id) == null)
                throw new ServiceException("待删除角色无效或不属于当前企业");
            if (mapper.assignmentsExcept(companyId, id, userId) > 0) throw new ServiceException("该角色仍被其他成员使用，无法删除");
        }
        if (deleteIds.contains(edit.roleId())) throw new ServiceException("请选择未删除的角色");
        Set<String> names = new HashSet<>();
        for (String name : BUILT_INS.values()) names.add(normalize(name));
        for (Map<String, Object> role : mapper.roles(companyId))
            if (!deleteIds.contains(number(role.get("id")))) names.add(normalize((String) role.get("name")));
        Map<Long, String> drafts = new LinkedHashMap<>();
        for (EnterpriseRoleEdit.NewRole draft : creates)
        {
            if (draft == null || draft.tempId() == null || draft.tempId() >= 0 || drafts.containsKey(draft.tempId()))
                throw new ServiceException("新增角色标识无效");
            String name = draft.name() == null ? "" : draft.name().strip();
            if (name.isEmpty() || name.codePointCount(0, name.length()) > 40 || name.chars().anyMatch(Character::isISOControl))
                throw new ServiceException("角色名称需为1至40个字符");
            if (!names.add(normalize(name))) throw new ServiceException("角色名称已存在");
            drafts.put(draft.tempId(), name);
        }
        if (edit.roleId() < 0 && !drafts.containsKey(edit.roleId())) throw new ServiceException("请选择有效角色");
        Long oldBase = mapper.baseRole(userId);
        // Check the selected permission template before writing any draft rows.
        long desiredBase = edit.roleId() < 0 ? 103L : resolveBase(companyId, edit.roleId());
        ensureManagerRemains(companyId, userId, oldBase, desiredBase);
        mapper.clearAssignment(companyId, userId);
        for (long id : deleteIds) mapper.deleteRole(companyId, id);
        Map<Long, Long> ids = new HashMap<>();
        try
        {
            for (Map.Entry<Long, String> draft : drafts.entrySet())
            {
                Map<String, Object> row = new HashMap<>();
                row.put("companyId", companyId); row.put("actorId", actorId); row.put("name", draft.getValue());
                mapper.insertRole(row);
                ids.put(draft.getKey(), number(row.get("id")));
            }
        }
        catch (DuplicateKeyException error) { throw new ServiceException("角色名称已存在，请刷新后重试"); }
        long selected = edit.roleId() < 0 ? ids.get(edit.roleId()) : edit.roleId();
        apply(companyId, userId, selected, desiredBase);
        String name = BUILT_INS.containsKey(selected) ? BUILT_INS.get(selected) : (String) mapper.role(companyId, selected).get("name");
        return Map.of("roleId", selected, "roleName", name, "baseRoleId", desiredBase,
                "permissionsChanged", !Objects.equals(oldBase, desiredBase));
    }

    /** Called within the existing invitation transaction; role IDs never reach sys_user_role unchecked. */
    public void validateInvitation(Long companyId, Long actorId, Long roleId)
    {
        lock(companyId);
        if (!Objects.equals(mapper.companyForUser(actorId), companyId)) throw new ServiceException("企业范围无效", 403);
        resolveBase(companyId, roleId == null ? 102L : roleId);
        if (Objects.equals(roleId, 101L) && mapper.isManager(companyId, actorId) == 0)
            throw new ServiceException("仅企业管理员可分配管理员角色", 403);
    }

    public void assignInvitation(Long companyId, Long userId, Long roleId)
    {
        long selected = roleId == null ? 102L : roleId;
        apply(companyId, userId, selected, resolveBase(companyId, selected));
    }

    /** 注册加入企业：仅允许HR、面试官或企业自定义角色，禁止自选管理员。 */
    public String validateJoinRole(Long companyId, Long roleId)
    {
        if (roleId == null) throw new ServiceException("请选择加入角色");
        if (Objects.equals(roleId, 101L)) throw new ServiceException("加入企业不能选择管理员角色");
        resolveBase(companyId, roleId);
        return BUILT_INS.containsKey(roleId) ? BUILT_INS.get(roleId) : (String) mapper.role(companyId, roleId).get("name");
    }

    public void assignJoinRole(Long companyId, Long userId, Long roleId)
    {
        apply(companyId, userId, roleId, resolveBase(companyId, roleId));
    }

    /** 注册页可选角色：基础HR/面试官 + 企业自定义角色。 */
    public List<Map<String, Object>> joinableRoles(Long companyId)
    {
        List<Map<String, Object>> roles = new ArrayList<>();
        for (long id : List.of(102L, 103L))
            roles.add(Map.of("roleId", id, "roleName", BUILT_INS.get(id)));
        for (Map<String, Object> row : mapper.roles(companyId))
            roles.add(Map.of("roleId", number(row.get("id")), "roleName", String.valueOf(row.get("name"))));
        return roles;
    }

    /** 企业侧审批加入申请前的管理员校验。 */
    public void requireManager(Long companyId, Long actorId)
    {
        if (mapper.isManager(companyId, actorId) == 0) throw new ServiceException("仅企业管理员可审批加入申请", 403);
    }

    private void lock(Long companyId)
    {
        if (companyId == null || mapper.lockCompany(companyId) == null) throw new ServiceException("企业不存在或尚未审核启用", 403);
    }
    private long resolveBase(Long companyId, Long id)
    {
        if (id == null) throw new ServiceException("请选择角色");
        if (BUILT_INS.containsKey(id)) return id;
        Map<String, Object> role = mapper.role(companyId, id);
        if (role == null || number(role.get("baseRoleId")) != 103L) throw new ServiceException("角色不存在或不属于当前企业");
        return 103L;
    }
    private void ensureManagerRemains(Long companyId, Long userId, Long oldBase, long nextBase)
    {
        if (Objects.equals(oldBase, 101L) && nextBase != 101L && mapper.managerCount(companyId) <= 1)
            throw new ServiceException("请至少保留一位企业管理员");
    }
    private void apply(Long companyId, Long userId, long selected, long base)
    {
        mapper.clearBaseRoles(userId);
        mapper.assignBaseRole(userId, base);
        if (!BUILT_INS.containsKey(selected)) mapper.assign(companyId, userId, selected);
    }
    private static String normalize(String name) { return name.strip().toLowerCase(Locale.ROOT); }
    private static long number(Object number) { return ((Number) number).longValue(); }
}
