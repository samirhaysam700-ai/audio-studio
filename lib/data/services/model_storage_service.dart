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

/// نتيجة فحص سلامة ملفات النموذج المحمّلة محلياً.
enum ModelIntegrityStatus {
  ok,
  missing,
  incomplete,
  corrupted,
}

/// خدمة إدارة تخزين وتحميل وحذف وفحص سلامة النماذج المحلية على الجهاز.
class ModelStorageService {
  ModelStorageService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(minutes: 20),
                followRedirects: true,
                maxRedirects: 8,
                headers: const {
                  'User-Agent': 'AudioStudioAndroid/1.0',
                },
              ),
            );

  final Dio _dio;
  final Map<String, CancelToken> _activeDownloads = {};

  /// الحد الأدنى المقبول من نسبة حجم الملف الفعلي مقارنة بالحجم المتوقع.
  static const double minValidSizeRatio = 0.99;

  /// توقيع ملفات GGML (whisper.cpp) في أول 4 بايتات (`lmgg` little-endian).
  static const List<int> _ggmlMagicBytes = [0x6c, 0x6d, 0x67, 0x67];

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

  Future<bool> _hasValidGgmlHeader(File file, ModelFileArtifact artifact) async {
    // Only enforce GGML magic check on Whisper transcription .bin models (> 2 MB).
    final isWhisperBin = artifact.relativePath.endsWith('.bin') &&
        artifact.relativePath.startsWith('ggml-') &&
        artifact.sizeBytes > 2 * 1024 * 1024;
    if (!isWhisperBin) return true;

    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final header = await raf.read(4);
      if (header.length < 4) return false;
      for (var i = 0; i < 4; i++) {
        if (header[i] != _ggmlMagicBytes[i]) return false;
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      await raf?.close();
    }
  }

  Future<ModelIntegrityStatus> verifyModelIntegrity(ModelSpec model) async {
    if (!model.isOffline) return ModelIntegrityStatus.ok;
    if (model.artifacts.isEmpty) return ModelIntegrityStatus.missing;

    final dir = await modelDirectory(model);
    var anyExists = false;

    for (final artifact in model.artifacts) {
      final file = File(p.join(dir.path, artifact.relativePath));
      if (!await file.exists()) {
        return anyExists
            ? ModelIntegrityStatus.incomplete
            : ModelIntegrityStatus.missing;
      }
      anyExists = true;
      final length = await file.length();
      if (length < 512) {
        return ModelIntegrityStatus.corrupted;
      }

      if (artifact.sizeBytes > 0) {
        final minExpected = (artifact.sizeBytes * minValidSizeRatio).round();
        if (length < minExpected) {
          return ModelIntegrityStatus.incomplete;
        }
      }

      if (!await _hasValidGgmlHeader(file, artifact)) {
        return ModelIntegrityStatus.corrupted;
      }
    }
    return ModelIntegrityStatus.ok;
  }

  Future<bool> isModelDownloaded(ModelSpec model) async {
    final status = await verifyModelIntegrity(model);
    return status == ModelIntegrityStatus.ok;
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

  Future<void> _downloadArtifactWithResume({
    required ModelFileArtifact artifact,
    required String partPath,
    required CancelToken cancelToken,
    required int completedBeforeCurrent,
    required int totalExpected,
    ModelDownloadProgressCallback? onProgress,
  }) async {
    const maxAttempts = 3;
    final partFile = File(partPath);

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        var existingBytes = 0;
        if (await partFile.exists()) {
          existingBytes = await partFile.length();
          if (artifact.sizeBytes > 0 && existingBytes > artifact.sizeBytes) {
            await partFile.delete();
            existingBytes = 0;
          }
        }

        // If already fully downloaded in .part, skip transfer.
        if (artifact.sizeBytes > 0 &&
            existingBytes >= (artifact.sizeBytes * minValidSizeRatio).round()) {
          onProgress?.call(
            completedBeforeCurrent + existingBytes,
            totalExpected,
            artifact.relativePath,
          );
          return;
        }

        final headers = <String, dynamic>{};
        if (existingBytes > 0) {
          headers['Range'] = 'bytes=$existingBytes-';
        }

        final response = await _dio.get<ResponseBody>(
          artifact.url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            headers: headers,
            validateStatus: (code) =>
                code != null && (code == 200 || code == 206 || code == 416),
          ),
        );

        final statusCode = response.statusCode ?? 200;
        if (statusCode == 416) {
          // Range invalid — restart cleanly.
          if (await partFile.exists()) await partFile.delete();
          existingBytes = 0;
          continue;
        }

        final append = statusCode == 206 && existingBytes > 0;
        if (!append && await partFile.exists()) {
          await partFile.delete();
          existingBytes = 0;
        }

        final sink = partFile.openWrite(
          mode: append ? FileMode.append : FileMode.write,
        );
        var receivedThisFile = existingBytes;
        final contentLengthHeader =
            int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
        final expectedFileBytes = artifact.sizeBytes > 0
            ? artifact.sizeBytes
            : (existingBytes + contentLengthHeader);

        try {
          await for (final chunk in response.data!.stream) {
            if (cancelToken.isCancelled) {
              throw DioException.requestCancelled(
                requestOptions: response.requestOptions,
                reason: 'Cancelled by user',
              );
            }
            sink.add(chunk);
            receivedThisFile += chunk.length;
            final overallReceived = completedBeforeCurrent + receivedThisFile;
            final overallTotal =
                totalExpected > 0 ? totalExpected : expectedFileBytes;
            onProgress?.call(
              overallReceived,
              overallTotal,
              artifact.relativePath,
            );
          }
          await sink.flush();
        } finally {
          await sink.close();
        }

        // Verify downloaded size after stream completes.
        final finalLength = await partFile.length();
        if (artifact.sizeBytes > 0 &&
            finalLength < (artifact.sizeBytes * minValidSizeRatio).round()) {
          throw AppFailure(
            code: FailureCode.networkUnavailable,
            arabicMessage:
                'انقطع تحميل الملف (${artifact.relativePath}) قبل اكتماله. جارٍ إعادة المحاولة...',
            technicalDetails:
                'Downloaded $finalLength bytes of expected ${artifact.sizeBytes} bytes',
          );
        }
        return;
      } on DioException catch (e) {
        if (CancelToken.isCancel(e) || attempt == maxAttempts) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      } catch (e) {
        if (cancelToken.isCancelled || attempt == maxAttempts) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }
  }

  Future<void> downloadModel(
    ModelSpec model, {
    ModelDownloadProgressCallback? onProgress,
    bool forceRedownload = false,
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

        if (!forceRedownload && await targetFile.exists()) {
          final existingLen = await targetFile.length();
          final minExpected = (artifact.sizeBytes * minValidSizeRatio).round();
          final validHeader = await _hasValidGgmlHeader(targetFile, artifact);
          if (artifact.sizeBytes > 0 &&
              existingLen >= minExpected &&
              validHeader) {
            completedBeforeCurrent += artifact.sizeBytes;
            onProgress?.call(
              completedBeforeCurrent,
              totalExpected,
              artifact.relativePath,
            );
            continue;
          }
          // Existing file is corrupt or truncated — remove it before redownloading.
          await targetFile.delete();
        }

        final partPath = '$targetPath.part';
        if (forceRedownload) {
          final partFile = File(partPath);
          if (await partFile.exists()) {
            await partFile.delete();
          }
        }

        await _downloadArtifactWithResume(
          artifact: artifact,
          partPath: partPath,
          cancelToken: cancelToken,
          completedBeforeCurrent: completedBeforeCurrent,
          totalExpected: totalExpected,
          onProgress: onProgress,
        );

        final partFile = File(partPath);
        if (!await _hasValidGgmlHeader(partFile, artifact)) {
          if (await partFile.exists()) await partFile.delete();
          throw AppFailure(
            code: FailureCode.modelLoadFailed,
            arabicMessage:
                'ملف النموذج المحمّل (${artifact.relativePath}) تالف أو غير صالح. يرجى إعادة المحاولة.',
          );
        }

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
          arabicMessage: 'تم إلغاء تحميل النموذج (يمكنك الاستكمال لاحقاً).',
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
