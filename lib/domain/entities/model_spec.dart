enum EngineKind {
  whisperOffline,
  sherpaOnnxOffline,
  cohereOnline,
  elevenLabsOnline,
}

/// ملف واحد ضمن نموذج قابل للتحميل (يدعم النماذج ذات الملف الواحد أو عدة ملفات مثل ONNX).
class ModelFileArtifact {
  const ModelFileArtifact({
    required this.relativePath,
    required this.url,
    required this.sizeBytes,
  });

  final String relativePath;
  final String url;
  final int sizeBytes;
}

/// مواصفات نموذج تفريغ صوتي ضمن محرك معين.
class ModelSpec {
  const ModelSpec({
    required this.id,
    required this.engineId,
    required this.engineKind,
    required this.displayName,
    required this.arabicDescription,
    required this.sizeBytes,
    required this.requiredRamMb,
    required this.minDeviceRamMb,
    required this.isOffline,
    this.isQuantized = false,
    this.isAuxVad = false,
    this.artifacts = const [],
    this.qualityScore = 3,
    this.speedScore = 3,
  });

  final String id;
  final String engineId;
  final EngineKind engineKind;
  final String displayName;
  final String arabicDescription;
  final int sizeBytes;
  final int requiredRamMb;
  final int minDeviceRamMb;
  final bool isOffline;
  final bool isQuantized;
  final bool isAuxVad;
  final List<ModelFileArtifact> artifacts;
  final int qualityScore;
  final int speedScore;
}
