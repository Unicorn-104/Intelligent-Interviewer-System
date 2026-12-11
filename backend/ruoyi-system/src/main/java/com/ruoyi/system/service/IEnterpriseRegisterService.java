package com.ruoyi.system.service;

import java.util.Map;

import org.springframework.web.multipart.MultipartFile;

/**
 * 企业自助注册服务
 *
 * @author ruoyi
 */
public interface IEnterpriseRegisterService
{
    /**
     * 企业自助注册：企业、账号、绑定与角色在同一事务内写入；选择已有企业时提交加入申请
     *
     * @param body 注册表单
     * @return 前端提示文案
     */
    public String register(Map<String, Object> body);

    /**
     * 注册页企业远程搜索
     */
    public java.util.List<Map<String, Object>> searchCompanies(String keyword);

    /**
     * 注册页加入已有企业的可选角色
     */
    public java.util.List<Map<String, Object>> listJoinRoles(Long companyId);

    /**
     * 企业自助注册：在最终提交时一并保存营业执照，避免用户中途退出留下孤立文件。
     *
     * @param body 注册表单
     * @param licenseFile 营业执照图片，可为空（兼容旧版客户端）
     */
    public void register(Map<String, Object> body, MultipartFile licenseFile);

    /**
     * 查询当前账号的企业绑定与审核状态
     *
     * @param userId 用户ID
     * @return 状态信息
     */
    public Map<String, Object> accountStatus(Long userId);
}
