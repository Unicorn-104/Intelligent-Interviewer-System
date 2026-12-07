import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../jobs/jobs_page.dart';

/// Uses the existing server-side job search and the existing schedule route.
class HomeSearchPage extends StatefulWidget {
  const HomeSearchPage({super.key, required this.onInterviews});
  final VoidCallback onInterviews;

  @override
  State<HomeSearchPage> createState() => _HomeSearchPageState();
}

class _HomeSearchPageState extends State<HomeSearchPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _jobs() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => JobsPage(initialKeyword: _query.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.homeBackground,
    appBar: AppBar(title: const Text('搜索')),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            key: const ValueKey('home-search-query'),
            controller: _query,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _jobs(),
            decoration: InputDecoration(
              hintText: '输入岗位名称 / 部门 / 关键词',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: '搜索岗位',
                onPressed: _jobs,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.homeBorder),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.work_outline_rounded,
                    color: AppColors.homePrimary,
                  ),
                  title: const Text('搜索岗位'),
                  subtitle: const Text('按岗位名称、部门或关键词查找'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _jobs,
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(
                    Icons.event_outlined,
                    color: AppColors.homePrimary,
                  ),
                  title: const Text('查找面试安排'),
                  subtitle: const Text('进入面试日程，按日期查看安排'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    Navigator.of(context).pop();
                    widget.onInterviews();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
