/// 企业所属行业的二级分类目录。
///
/// 一级分类用于左侧导航，二级分类是最终保存到企业资料的行业名称。
/// 目录为 App 内置静态数据，不新增接口或数据库字段。
class CompanyIndustryGroup {
  const CompanyIndustryGroup(this.name, this.industries);

  final String name;
  final List<String> industries;
}

class CompanyIndustryMatch {
  const CompanyIndustryMatch(this.primary, this.industry);

  final String primary;
  final String industry;
}

const companyIndustryGroups = <CompanyIndustryGroup>[
  CompanyIndustryGroup('互联网/AI', [
    '互联网',
    '人工智能',
    '软件服务',
    'IT服务',
    '电子商务',
    '云计算',
    '大数据',
    '信息安全',
    '计算机硬件',
    '网络设备',
    '游戏',
    '社交网络',
    '企业服务',
  ]),
  CompanyIndustryGroup('产品', [
    '企业软件',
    'SaaS',
    '协同办公',
    '工具软件',
    '内容平台',
    '电商平台',
    '社交产品',
    '金融产品',
    '教育产品',
    '医疗产品',
    '硬件产品',
  ]),
  CompanyIndustryGroup('运营/客服', [
    '内容运营',
    '电商运营',
    '用户增长',
    '社群运营',
    '新媒体',
    '直播运营',
    '本地生活运营',
    '客服外包',
    '呼叫中心',
    '内容审核',
  ]),
  CompanyIndustryGroup('设计', [
    'UI/UX设计',
    '视觉设计',
    '平面设计',
    '品牌设计',
    '包装设计',
    '工业设计',
    '室内设计',
    '服装设计',
    '三维动画',
    '广告设计',
    '展览展示',
    '文创设计',
  ]),
  CompanyIndustryGroup('影视/传媒', [
    '影视制作',
    '短视频',
    '直播',
    '广告传媒',
    '出版',
    '新闻媒体',
    '广播',
    '影视发行',
    '摄影摄像',
    '动漫',
    '演艺',
  ]),
  CompanyIndustryGroup('人力/财政', [
    '人力资源服务',
    '招聘服务',
    '劳务派遣',
    '猎头',
    '培训服务',
    '薪酬外包',
    '财税服务',
    '行政服务',
  ]),
  CompanyIndustryGroup('财务/审计', [
    '会计服务',
    '审计服务',
    '税务服务',
    '代理记账',
    '资产评估',
    '成本管理',
    '资金管理',
    '财务风控',
  ]),
  CompanyIndustryGroup('咨询/翻译', [
    '管理咨询',
    '战略咨询',
    '财务咨询',
    '人力资源咨询',
    '法律咨询',
    '翻译服务',
    '本地化服务',
    '口译服务',
  ]),
  CompanyIndustryGroup('教育培训', [
    '早教',
    'K12教育',
    '高等教育',
    '职业教育',
    '语言培训',
    '艺术培训',
    '在线教育',
    '教育科技',
    '留学服务',
    '企业培训',
  ]),
  CompanyIndustryGroup('销售', [
    '批发零售',
    '渠道分销',
    '电话销售',
    '门店零售',
    '房产经纪',
    '汽车流通',
    '保险代理',
    '销售外包',
    '商务服务',
  ]),
  CompanyIndustryGroup('供应链/物流', [
    '供应链服务',
    '仓储服务',
    '运输服务',
    '配送服务',
    '物流科技',
    '关务服务',
    '货运代理',
    '快递',
    '冷链物流',
  ]),
  CompanyIndustryGroup('房地产/建筑', [
    '房地产开发',
    '房地产经纪',
    '物业管理',
    '建筑设计',
    '结构设计',
    '施工总包',
    '工程造价',
    '工程监理',
    '装饰装修',
    '园林景观',
    '城市规划',
  ]),
  CompanyIndustryGroup('医疗健康', [
    '综合医院',
    '专科医院',
    '诊所',
    '医疗器械',
    '生物制药',
    '医药流通',
    '健康管理',
    '体检服务',
    '康复医疗',
    '养老机构',
    '互联网医疗',
  ]),
  CompanyIndustryGroup('酒店/旅游', [
    '酒店',
    '民宿',
    '旅行社',
    '景区运营',
    'OTA',
    '旅游产品',
    '导游服务',
    '会展服务',
  ]),
  CompanyIndustryGroup('汽车', [
    '整车制造',
    '汽车零部件',
    '汽车经销',
    '汽车维修',
    '汽车金融',
    '新能源汽车',
    '智能驾驶',
    '汽车服务',
  ]),
  CompanyIndustryGroup('生产制造', [
    '机械制造',
    '电子制造',
    '食品制造',
    '化工制造',
    '服装制造',
    '家具制造',
    '印刷包装',
    '生产管理',
    '质量管理',
    '工艺工程',
    '设备维护',
  ]),
  CompanyIndustryGroup('电子/电气', [
    '电子工程',
    '电气工程',
    '半导体',
    '集成电路',
    'PCB',
    '嵌入式',
    '自动化',
    '仪器仪表',
    '光电',
    '通信设备',
  ]),
  CompanyIndustryGroup('采购/贸易', [
    '外贸',
    '内贸',
    '进出口',
    '供应商管理',
    '采购服务',
    '贸易跟单',
    '报关服务',
  ]),
  CompanyIndustryGroup('市场/公关', [
    '市场营销',
    '品牌公关',
    '广告投放',
    '媒介代理',
    '活动策划',
    '文案策划',
    '市场调研',
    '社交媒体',
    '公关服务',
  ]),
  CompanyIndustryGroup('生活服务', [
    '家政服务',
    '保洁服务',
    '维修服务',
    '美容美发',
    '健身服务',
    '宠物服务',
    '婚庆服务',
    '摄影服务',
    '洗衣服务',
    '社区服务',
  ]),
  CompanyIndustryGroup('餐饮', [
    '餐厅',
    '咖啡',
    '茶饮',
    '烘焙',
    '快餐',
    '火锅',
    '餐饮管理',
    '厨师服务',
    '食品安全',
  ]),
  CompanyIndustryGroup('能源/环保', [
    '新能源',
    '电力',
    '石油',
    '天然气',
    '煤炭',
    '环保工程',
    '水处理',
    '固废处理',
    '环境监测',
    '节能服务',
  ]),
  CompanyIndustryGroup('金融', [
    '银行',
    '证券',
    '保险',
    '基金',
    '信托',
    '期货',
    '支付',
    '金融科技',
    '投资',
    '信贷',
    '金融风控',
  ]),
];

Iterable<String> get allCompanyIndustries =>
    companyIndustryGroups.expand((group) => group.industries);

/// 兼容旧数据中的“一级/二级”写法，返回可匹配的二级行业。
String? normalizeCompanyIndustry(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (allCompanyIndustries.contains(text)) return text;
  final tail = text.split(RegExp(r'[/·>]')).last.trim();
  return allCompanyIndustries.contains(tail) ? tail : null;
}

List<CompanyIndustryMatch> searchCompanyIndustries(String query) {
  final keyword = query.trim().toLowerCase();
  if (keyword.isEmpty) return const [];
  return [
    for (final group in companyIndustryGroups)
      for (final industry in group.industries)
        if (group.name.toLowerCase().contains(keyword) ||
            industry.toLowerCase().contains(keyword))
          CompanyIndustryMatch(group.name, industry),
  ];
}
