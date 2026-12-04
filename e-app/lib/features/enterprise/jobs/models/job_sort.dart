enum JobSortDimension {
  defaultOrder('综合', 'latestApplyTime'),
  published('最新', 'publishTime'),
  applicants('投递', 'applicantCount'),
  salary('薪资', 'salaryMax');

  const JobSortDimension(this.label, this.field);
  final String label;
  final String field;

  String directionLabel(bool ascending) => switch (this) {
    applicants => ascending ? '少到多' : '多到少',
    salary => ascending ? '低到高' : '高到低',
    defaultOrder => '默认排序',
    published => ascending ? '旧到新' : '新到旧',
  };
}
