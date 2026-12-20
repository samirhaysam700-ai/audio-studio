import 'package:flutter/foundation.dart';

import '../../data/repositories/history_repository.dart';
import '../../domain/entities/transcript_record.dart';

class HistoryController extends ChangeNotifier {
  HistoryController({required HistoryRepository repository})
      : _repository = repository;

  final HistoryRepository _repository;

  List<TranscriptRecord> _records = const [];
  String _searchQuery = '';
  bool _loading = false;

  List<TranscriptRecord> get records => _records;
  String get searchQuery => _searchQuery;
  bool get isLoading => _loading;

  Future<void> load({String? query}) async {
    if (query != null) {
      _searchQuery = query;
    }
    _loading = true;
    notifyListeners();
    try {
      _records = await _repository.getAll(query: _searchQuery);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> saveRecord(TranscriptRecord record) async {
    await _repository.save(record);
    await load();
  }

  Future<void> updateRecord(TranscriptRecord record) async {
    await _repository.update(record);
    await load();
  }

  Future<void> deleteRecord(String id) async {
    await _repository.delete(id);
    await load();
  }
}
