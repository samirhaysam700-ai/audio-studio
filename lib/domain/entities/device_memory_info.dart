class DeviceMemoryInfo {
  const DeviceMemoryInfo({
    required this.totalRamMb,
    required this.availableRamMb,
    required this.lowMemory,
    required this.cpuCores,
  });

  final int totalRamMb;
  final int availableRamMb;
  final bool lowMemory;
  final int cpuCores;

  double get totalRamGb => totalRamMb / 1024.0;
  double get availableRamGb => availableRamMb / 1024.0;

  int get recommendedThreads {
    if (cpuCores <= 2) return 2;
    if (cpuCores <= 4) return 3;
    if (cpuCores <= 6) return 4;
    return 4;
  }

  static const DeviceMemoryInfo fallback = DeviceMemoryInfo(
    totalRamMb: 4096,
    availableRamMb: 1800,
    lowMemory: false,
    cpuCores: 4,
  );
}
