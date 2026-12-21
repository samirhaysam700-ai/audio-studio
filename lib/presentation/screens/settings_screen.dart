import 'package:flutter/material.dart';

import '../../data/services/secure_key_store.dart';
import '../controllers/model_manager_controller.dart';
import '../controllers/studio_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.apiKeyStore,
    required this.studioController,
    required this.modelManagerController,
  });

  final ApiKeyStore apiKeyStore;
  final StudioController studioController;
  final ModelManagerController modelManagerController;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _keyController = TextEditingController();
  bool _hasSavedKey = false;
  bool _obscure = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadKeyState();
  }

  Future<void> _loadKeyState() async {
    final hasKey = await widget.apiKeyStore.hasCohereApiKey();
    if (mounted) {
      setState(() => _hasSavedKey = hasKey);
    }
  }

  Future<void> _saveKey() async {
    final value = _keyController.text.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مفتاح Cohere API أولاً.')),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      await widget.apiKeyStore.saveCohereApiKey(value);
      await widget.modelManagerController.refreshAll();
      _keyController.clear();
      if (mounted) {
        setState(() => _hasSavedKey = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ مفتاح Cohere مشفراً بنجاح.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteKey() async {
    setState(() => _busy = true);
    try {
      await widget.apiKeyStore.deleteCohereApiKey();
      await widget.modelManagerController.refreshAll();
      if (mounted) {
        setState(() => _hasSavedKey = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف مفتاح Cohere من الجهاز.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.studioController,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.vpn_key_rounded, color: cs.secondary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'مفتاح Cohere API (اختياري)',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text(
                            _hasSavedKey ? 'محفوظ ومشفّر' : 'غير مُعدّ',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          backgroundColor: _hasSavedKey
                              ? cs.primary.withValues(alpha: 0.18)
                              : cs.surfaceContainerHighest,
                          side: BorderSide.none,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'لتفعيل نماذج cohere-transcribe-2.0 و cohere-transcribe-2.0-nano السحابية. يُحفظ المفتاح مشفراً داخل Android Keystore ولا يغادر جهازك إلا نحو api.cohere.com.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _keyController,
                      obscureText: _obscure,
                      enableSuggestions: false,
                      autocorrect: false,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: _hasSavedKey
                            ? 'أدخل مفتاحاً جديداً لاستبدال الحالي'
                            : 'أدخل Cohere API Key',
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _saveKey,
                            icon: const Icon(Icons.lock_rounded, size: 18),
                            label: const Text('حفظ مشفّر'),
                          ),
                        ),
                        if (_hasSavedKey) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _deleteKey,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: cs.error,
                            ),
                            label: Text(
                              'حذف',
                              style: TextStyle(color: cs.error),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('الوضع الليلي'),
                    subtitle: const Text('واجهة داكنة مريحة للعين'),
                    secondary: const Icon(Icons.dark_mode_rounded),
                    value: widget.studioController.isDarkMode,
                    onChanged: (_) => widget.studioController.toggleTheme(),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('تفعيل VAD وتقسيم الصوت الطويل'),
                    subtitle: const Text(
                      'تخطي الصمت وتقسيم الملفات الطويلة لتحسين الدقة والسرعة',
                    ),
                    secondary: const Icon(Icons.graphic_eq_rounded),
                    value: widget.studioController.enableVad,
                    onChanged: widget.studioController.setEnableVad,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text('تنقية الصوت قبل التفريغ تلقائياً'),
                    subtitle: const Text(
                      'عزل الضوضاء وتطبيع الصوت عبر FFmpeg لتحسين دقة النماذج',
                    ),
                    secondary: const Icon(Icons.noise_aware_rounded),
                    value: widget.studioController.enhanceSpeech,
                    onChanged: widget.studioController.setEnhanceSpeech,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: Icon(Icons.verified_user_rounded, color: cs.primary),
                title: const Text('Audio Studio — مجاني وبلا إعلانات'),
                subtitle: const Text(
                  'يعمل محلياً بالكامل بدون أي سيرفر خاص أو تتبع. كل المحركات مستقلة وقابلة للاختيار.',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
