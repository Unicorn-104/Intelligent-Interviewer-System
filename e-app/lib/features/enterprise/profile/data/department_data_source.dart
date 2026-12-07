import 'package:flutter/foundation.dart';

import '../../../../api/enterprise_management_api.dart';
import '../../../../core/network/api_exception.dart';

class DepartmentDataSource {
  const DepartmentDataSource();

  Future<Map<String, dynamic>> load() => loadDepartmentOverview();
  Future<void> create(Map<String, Object?> fields) => addDepartment(fields);
  Future<void> update(int id, Map<String, Object?> fields) =>
      updateDepartment(id, fields);
  Future<void> delete(int id) => removeDepartment(id);
}

/// Shared by the directory and its detail routes, so mutations refresh every level.
class DepartmentDirectoryController extends ChangeNotifier {
  DepartmentDirectoryController(this.source);
  final DepartmentDataSource source;
  Map<String, dynamic> overview = const {};
  List<Map<String, dynamic>> departments = const [];
  bool loaded = false;
  bool loading = false;
  String? error;
  bool _disposed = false;
  Future<void>? _pending;

  Future<void> refresh() =>
      _pending ??= _load().whenComplete(() => _pending = null);

  Future<void> _load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await source.load();
      if (_disposed) return;
      overview = result;
      final rows = result['depts'];
      departments = rows is List
          ? rows
                .whereType<Map>()
                .map((d) => Map<String, dynamic>.from(d))
                .toList()
          : [];
      loaded = true;
    } catch (failure) {
      if (!_disposed) error = departmentFailure(failure);
    } finally {
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> save(int? id, Map<String, Object?> fields) async {
    if (id == null) {
      await source.create(fields);
    } else {
      await source.update(id, fields);
    }
    // A successful write remains successful even if reloading fails.
    await refresh();
  }

  Future<void> delete(int id) async {
    await source.delete(id);
    if (_disposed) return;
    departments = departments
        .where((d) => int.tryParse('${d['id']}') != id)
        .toList();
    notifyListeners();
    await refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String departmentFailure(Object error) =>
    error is ApiException ? error.message : '请求失败，请稍后重试';
