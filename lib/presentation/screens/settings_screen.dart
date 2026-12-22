import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/secure_key_store.dart';
import '../../engines/elevenlabs/elevenlabs_engine_plugin.dart';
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
  final TextEditingController _elevenLabsKeyController =
      TextEditingController();
  final TextEditingController _cohereKeyController = TextEditingController();

  bool _hasElevenLabsKey = false;
  bool _obscureElevenLabs = true;
  bool _elevenLabsBusy = false;
  bool _elevenLabsDiarize = false;

  bool _hasCohereKey = false;
  bool _obscureCohere = true;
  bool _cohereBusy = false;

  @override
  void initState() {
    super.initState();
    _loadSettingsState();
  }

  Future<void> _loadSettingsState() async {
    final hasElevenLabs = await widget.apiKeyStore.hasElevenLabsApiKey();
    final hasCohere = await widget.apiKeyStore.hasCohereApiKey();
    final prefs = await SharedPreferences.getInstance();
    final diarize =
        prefs.getBool(ElevenLabsEnginePlugin.diarizePrefKey) ?? false;
    if (mounted) {
      setState(() {
        _hasElevenLabsKey = hasElevenLabs;
        _hasCohereKey = hasCohere;
        _elevenLabsDiarize = diarize;
      });
    }
  }

  Future<void> _pasteInto(TextEditingController controller) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الحافظة فارغة.')),
        );
      }
      return;
    }
    controller.text = text;
  }

  Future<void> _saveElevenLabsKey() async {
    final value = _elevenLabsKeyController.text.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مفتاح ElevenLabs API أولاً.')),
      );
      return;
    }

    setState(() => _elevenLabsBusy = true);
    try {
      await widget.apiKeyStore.saveElevenLabsApiKey(value);
      await widget.modelManagerController.refreshAll();
      _elevenLabsKeyController.clear();
      if (mounted) {
        setState(() => _hasElevenLabsKey = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ مفتاح ElevenLabs مشفراً بنجاح.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _elevenLabsBusy = false);
    }
  }

  Future<void> _deleteElevenLabsKey() async {
    setState(() => _elevenLabsBusy = true);
    try {
      await widget.apiKeyStore.deleteElevenLabsApiKey();
      await widget.modelManagerController.refreshAll();
      if (mounted) {
        setState(() => _hasElevenLabsKey = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف مفتاح ElevenLabs من الجهاز.')),
        );
      }
    } finally {
      if (mounted) setState(() => _elevenLabsBusy = false);
    }
  }

  Future<void> _activateElevenLabsScribeV3() async {
    await widget.modelManagerController
        .selectActiveModel(ElevenLabsEnginePlugin.scribeV3Model);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تفعيل نموذج ElevenLabs Scribe v3 للتفريغ.'),
        ),
      );
    }
  }

  Future<void> _setElevenLabsDiarize(bool value) async {
    setState(() => _elevenLabsDiarize = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(ElevenLabsEnginePlugin.diarizePrefKey, value);
  }

  Future<void> _saveCohereKey() async {
    final value = _cohereKeyController.text.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مفتاح Cohere API أولاً.')),
      );
      return;
    }

    setState(() => _cohereBusy = true);
    try {
      await widget.apiKeyStore.saveCohereApiKey(value);
      await widget.modelManagerController.refreshAll();
      _cohereKeyController.clear();
      if (mounted) {
        setState(() => _hasCohereKey = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ مفتاح Cohere مشفراً بنجاح.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _cohereBusy = false);
    }
  }

  Future<void> _deleteCohereKey() async {
    setState(() => _cohereBusy = true);
    try {
      await widget.apiKeyStore.deleteCohereApiKey();
      await widget.modelManagerController.refreshAll();
      if (mounted) {
        setState(() => _hasCohereKey = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف مفتاح Cohere من الجهاز.')),
        );
      }
    } finally {
      if (mounted) setState(() => _cohereBusy = false);
    }
  }

  @override
  void dispose() {
    _elevenLabsKeyController.dispose();
    _cohereKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.studioController,
        widget.modelManagerController,
      ]),
      builder: (context, _) {
        final isScribeV3Active = widget.modelManagerController.activeModelId ==
            ElevenLabsEnginePlugin.scribeV3ModelId;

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
                        Icon(Icons.graphic_eq_rounded, color: cs.primary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'مفتاح ElevenLabs API (سحابي)',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text(
                            _hasElevenLabsKey ? 'محفوظ ومشفّر' : 'غير مُعدّ',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          backgroundColor: _hasElevenLabsKey
                              ? cs.primary.withValues(alpha: 0.18)
                              : cs.surfaceContainerHighest,
                          side: BorderSide.none,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'لتفعيل نماذج ElevenLabs Scribe v3 و Scribe v2 السحابية بدقة فائقة للعربية. يُحفظ المفتاح مشفراً داخل Android Keystore ولا يغادر جهازك إلا نحو api.elevenlabs.io.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _elevenLabsKeyController,
                      obscureText: _obscureElevenLabs,
                      enableSuggestions: false,
                      autocorrect: false,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: _hasElevenLabsKey
                            ? 'أدخل مفتاحاً جديداً لاستبدال الحالي'
                            : 'أدخل ElevenLabs API Key (sk_...)',
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'لصق من الحافظة',
                              onPressed: () =>
                                  _pasteInto(_elevenLabsKeyController),
                              icon: const Icon(Icons.content_paste_rounded),
                            ),
                            IconButton(
                              onPressed: () => setState(
                                () => _obscureElevenLabs = !_obscureElevenLabs,
                              ),
                              icon: Icon(
                                _obscureElevenLabs
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed:
                                _elevenLabsBusy ? null : _saveElevenLabsKey,
                            icon: const Icon(Icons.lock_rounded, size: 18),
                            label: const Text('حفظ مشفّر'),
                          ),
                        ),
                        if (_hasElevenLabsKey) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed:
                                _elevenLabsBusy ? null : _deleteElevenLabsKey,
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
                    if (_hasElevenLabsKey && !isScribeV3Active) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _activateElevenLabsScribeV3,
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('تفعيل ElevenLabs Scribe v3 الآن'),
                        ),
                      ),
                    ],
                    const Divider(height: 20),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'تمييز المتحدثين (Diarization)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'فصل وتسمية المتحدثين تلقائياً في التسجيلات الجماعية عبر ElevenLabs',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      value: _elevenLabsDiarize,
                      onChanged: _setElevenLabsDiarize,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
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
                            _hasCohereKey ? 'محفوظ ومشفّر' : 'غير مُعدّ',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          backgroundColor: _hasCohereKey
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
                      controller: _cohereKeyController,
                      obscureText: _obscureCohere,
                      enableSuggestions: false,
                      autocorrect: false,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: _hasCohereKey
                            ? 'أدخل مفتاحاً جديداً لاستبدال الحالي'
                            : 'أدخل Cohere API Key',
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'لصق من الحافظة',
                              onPressed: () =>
                                  _pasteInto(_cohereKeyController),
                              icon: const Icon(Icons.content_paste_rounded),
                            ),
                            IconButton(
                              onPressed: () => setState(
                                () => _obscureCohere = !_obscureCohere,
                              ),
                              icon: Icon(
                                _obscureCohere
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _cohereBusy ? null : _saveCohereKey,
                            icon: const Icon(Icons.lock_rounded, size: 18),
                            label: const Text('حفظ مشفّر'),
                          ),
                        ),
                        if (_hasCohereKey) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _cohereBusy ? null : _deleteCohereKey,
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
