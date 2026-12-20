import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/model_spec.dart';

typedef ModelDownloadProgressCallback = void Function(
  int receivedBytes,
  int totalBytes,
  String currentFile,
);

/// خدمة إدارة تخزين وتحميل وحذف النماذج المحلية على الجهاز.
class ModelStorageService {
  ModelStorageService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(minutes: 15),
                followRedirects: true,
                maxRedirects: 8,
              ),
            );

  final Dio _dio;
  final Map<String, CancelToken> _activeDownloads = {};

  Future<Directory> _modelsRoot() async {
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(docs.path, 'models'));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    return root;
  }

  Future<Directory> modelDirectory(ModelSpec model) async {
    final root = await _modelsRoot();
    return Directory(p.join(root.path, model.id));
  }

  Future<String> primaryFilePath(ModelSpec model) async {
    final dir = await modelDirectory(model);
    if (model.artifacts.isEmpty) {
      return dir.path;
    }
    return p.join(dir.path, model.artifacts.first.relativePath);
  }

  Future<bool> isModelDownloaded(ModelSpec model) async {
    if (!model.isOffline) return true;
    if (model.artifacts.isEmpty) return false;
    final dir = await modelDirectory(model);
    for (final artifact in model.artifacts) {
      final file = File(p.join(dir.path, artifact.relativePath));
      if (!await file.exists()) return false;
      final length = await file.length();
      if (length < 512) return false;
    }
    return true;
  }

  Future<int> installedBytes(ModelSpec model) async {
    if (!model.isOffline) return 0;
    final dir = await modelDirectory(model);
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && !entity.path.endsWith('.part')) {
        total += await entity.length();
      }
    }
    return total;
  }

  bool isDownloading(String modelId) => _activeDownloads.containsKey(modelId);

  Future<void> downloadModel(
    ModelSpec model, {
    ModelDownloadProgressCallback? onProgress,
  }) async {
    if (!model.isOffline || model.artifacts.isEmpty) return;
    if (_activeDownloads.containsKey(model.id)) {
      throw const AppFailure(
        code: FailureCode.unknown,
        arabicMessage: 'التحميل قيد التنفيذ بالفعل لهذا النموذج.',
      );
    }

    final cancelToken = CancelToken();
    _activeDownloads[model.id] = cancelToken;

    try {
      final dir = await modelDirectory(model);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final totalExpected = model.artifacts.fold<int>(
        0,
        (sum, item) => sum + item.sizeBytes,
      );
      var completedBeforeCurrent = 0;

      for (final artifact in model.artifacts) {
        final targetPath = p.join(dir.path, artifact.relativePath);
        final targetFile = File(targetPath);
        await targetFile.parent.create(recursive: true);

        if (await targetFile.exists() &&
            await targetFile.length() >= (artifact.sizeBytes * 0.95).round()) {
          completedBeforeCurrent += artifact.sizeBytes;
          onProgress?.call(
            completedBeforeCurrent,
            totalExpected,
            artifact.relativePath,
          );
          continue;
        }

        final partPath = '$targetPath.part';
        final partFile = File(partPath);
        if (await partFile.exists()) {
          await partFile.delete();
        }

        await _dio.download(
          artifact.url,
          partPath,
          cancelToken: cancelToken,
          deleteOnError: true,
          onReceiveProgress: (received, total) {
            final overallReceived = completedBeforeCurrent + received;
            final overallTotal = totalExpected > 0
                ? totalExpected
                : (total > 0 ? total : artifact.sizeBytes);
            onProgress?.call(
              overallReceived,
              overallTotal,
              artifact.relativePath,
            );
          },
        );

        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        await partFile.rename(targetPath);
        completedBeforeCurrent += artifact.sizeBytes;
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw const AppFailure(
          code: FailureCode.transcriptionCancelled,
          arabicMessage: 'تم إلغاء تحميل النموذج.',
        );
      }
      throw ArabicErrorMapper.map(e);
    } catch (e) {
      throw ArabicErrorMapper.map(e);
    } finally {
      _activeDownloads.remove(model.id);
    }
  }

  void cancelDownload(String modelId) {
    final token = _activeDownloads[modelId];
    if (token != null && !token.isCancelled) {
      token.cancel('User cancelled download');
    }
  }

  Future<void> deleteModel(ModelSpec model) async {
    cancelDownload(model.id);
    final dir = await modelDirectory(model);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}
