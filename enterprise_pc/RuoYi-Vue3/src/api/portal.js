import request from '@/utils/request'

// 企业自助注册（无需登录）
export function registerEnterprise(data) {
  return request({
    url: '/register/enterprise',
    method: 'post',
    data,
    headers: {
      isToken: false,
      repeatSubmit: false
    }
  })
}

// 当前账号企业审核状态
export function getAccountStatus() {
  return request({
    url: '/enterprise/account/status',
    method: 'get'
  })
}

// 注册页企业远程搜索（仅已审核通过企业）
export function listRegisterCompanies(keyword) {
  return request({
    url: '/register/enterprise/companies',
    method: 'get',
    params: { keyword },
    headers: {
      isToken: false
    }
  })
}

// 注册页加入已有企业的可选角色
export function listRegisterRoles(companyId) {
  return request({
    url: `/register/enterprise/companies/${companyId}/roles`,
    method: 'get',
    headers: {
      isToken: false
    }
  })
}

// 注册页上传营业执照（无需登录）
export function uploadEnterpriseLicense(file) {
  const data = new FormData()
  data.append('file', file)
  return request({
    url: '/register/enterprise/upload',
    method: 'post',
    data,
    headers: {
      isToken: false
    }
  })
}
