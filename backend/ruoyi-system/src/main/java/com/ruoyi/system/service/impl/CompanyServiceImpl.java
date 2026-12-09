package com.ruoyi.system.service.impl;

import java.util.Date;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.DateUtils;
import com.ruoyi.system.domain.Company;
import com.ruoyi.system.mapper.CompanyMapper;
import com.ruoyi.system.service.ICompanyService;

/**
 * 企业信息Service业务层处理
 *
 * @author TQY
 */
@Service
@Transactional(rollbackFor = Exception.class)
public class CompanyServiceImpl implements ICompanyService
{
    @Autowired
    private CompanyMapper companyMapper;

    @Override
    public Company selectCompanyByCmpId(Long cmpId)
    {
        return companyMapper.selectCompanyByCmpId(cmpId);
    }

    @Override
    public List<Company> selectCompanyList(Company company)
    {
        return companyMapper.selectCompanyList(company);
    }

    @Override
    public int insertCompany(Company company)
    {
        company.setCmpCreatedAt(DateUtils.getNowDate());
        return companyMapper.insertCompany(company);
    }

    @Override
    public int updateCompany(Company company)
    {
        return companyMapper.updateCompany(company);
    }

    @Override
    public int deleteCompanyByCmpId(Long cmpId)
    {
        return companyMapper.deleteCompanyByCmpId(cmpId);
    }

    @Override
    public int verifyCompany(Long cmpId, Integer verifyStatus, Long verifyBy, String rejectReason)
    {
        Company company = new Company();
        company.setCmpId(cmpId);
        company.setCmpVerifyStatus(verifyStatus);
        company.setCmpVerifyAt(DateUtils.getNowDate());
        company.setCmpVerifyBy(verifyBy);
        company.setVerifyRemark(verifyStatus != null && verifyStatus == 2 ? rejectReason : null);
        int rows = companyMapper.verifyCompany(company);
        // 审核通过仅同步创始人绑定，避免静默通过其他成员的加入申请；驳回/重置仍全量同步
        if (verifyStatus != null && verifyStatus == 1)
        {
            companyMapper.approveFounderBindings(cmpId);
        }
        else
        {
            int bindingStatus = verifyStatus != null && verifyStatus == 2 ? 2 : 0;
            companyMapper.updateBindingStatusByCompany(cmpId, bindingStatus);
        }
        return rows;
    }

    @Override
    public List<Map<String, Object>> listCompanyBindings(Long companyId, Integer status)
    {
        return companyMapper.selectCompanyBindings(companyId, status);
    }

    @Override
    public int auditCompanyBinding(Long companyId, Long bndId, Integer status, Long auditBy)
    {
        if (companyId == null)
        {
            throw new ServiceException("企业ID不能为空");
        }
        if (status == null || (status != 1 && status != 2))
        {
            throw new ServiceException("审核状态无效");
        }
        Company company = companyMapper.selectCompanyByCmpId(companyId);
        if (company == null)
        {
            throw new ServiceException("企业不存在");
        }
        if (status == 1 && (company.getCmpVerifyStatus() == null || company.getCmpVerifyStatus() != 1))
        {
            throw new ServiceException("企业未通过审核，无法通过成员加入申请");
        }
        int rows = companyMapper.updateBindingAudit(bndId, companyId, status, auditBy);
        if (rows == 0)
        {
            throw new ServiceException("该申请已处理或不存在");
        }
        return rows;
    }

    @Override
    public int resetVerify(Long cmpId)
    {
        Company company = new Company();
        company.setCmpId(cmpId);
        company.setCmpVerifyStatus(0);
        company.setCmpVerifyAt(null);
        company.setCmpVerifyBy(null);
        company.setVerifyRemark(null);
        int rows = companyMapper.verifyCompany(company);
        companyMapper.updateBindingStatusByCompany(cmpId, 0);
        return rows;
    }

    @Override
    public int changeStatus(Long cmpId, Integer status)
    {
        Company company = new Company();
        company.setCmpId(cmpId);
        company.setCmpStatus(status);
        return companyMapper.updateCompany(company);
    }
}
