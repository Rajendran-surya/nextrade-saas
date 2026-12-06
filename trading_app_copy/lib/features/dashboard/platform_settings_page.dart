import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/api/api_client.dart';
import '../../core/theme/app_preferences.dart';

class PlatformSettingsPage extends StatefulWidget {
  const PlatformSettingsPage({super.key});
  @override
  State<PlatformSettingsPage> createState() => _PlatformSettingsPageState();
}

class _PlatformSettingsPageState extends State<PlatformSettingsPage> {
  final _name = TextEditingController();
  final _whatsapp = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _logo;
  String? _favicon;
  String? _error;
  final _preferences = AppPreferences.instance;

  @override
  void initState() {
    super.initState();
    _name.text = _preferences.appName;
    _whatsapp.text = _preferences.whatsappNumber;
    _logo = _preferences.logoBase64;
    _favicon = _preferences.faviconBase64;
    _loadBranding();
  }

  @override
  void dispose() {
    _name.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  dynamic _unwrap(dynamic value) {
    if (value is Map && value.containsKey('data')) return _unwrap(value['data']);
    return value;
  }

  Future<void> _loadBranding() async {
    try {
      final response = await ApiClient.instance.get('/api/v1/settings');
      final rows = _unwrap(response.data);
      if (rows is List) {
        for (final row in rows.whereType<Map>()) {
          if (row['key']?.toString() != 'app.branding') continue;
          final raw = row['value'];
          final config = raw is Map ? raw : raw is String ? jsonDecode(raw) : null;
          if (config is Map) {
            _name.text = (config['appName'] ?? _name.text).toString();
            _whatsapp.text = (config['whatsappNumber'] ?? _whatsapp.text).toString();
            _logo = config['logoBase64']?.toString() ?? _logo;
            _favicon = config['faviconBase64']?.toString() ?? _favicon;
          }
        }
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = 'Could not load saved platform branding: $e'; });
    }
  }

  Future<void> _chooseLogo() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return;
    final length = await file.length();
    if (length != null && length > 60 * 1024) {
      _notice('Please choose a compressed PNG, JPG or WebP logo under 60 KB.');
      return;
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 60 * 1024) {
      _notice('Please choose a compressed PNG, JPG or WebP logo under 60 KB.');
      return;
    }
    if (!mounted) return;
    setState(() => _logo = base64Encode(bytes));
  }

  Future<void> _chooseFavicon() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 60 * 1024) {
      _notice('Please choose a favicon under 60 KB.');
      return;
    }
    if (!mounted) return;
    setState(() => _favicon = base64Encode(bytes));
  }

  Future<void> _saveBranding() async {
    final name = _name.text.trim();
    final phone = _whatsapp.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (name.isEmpty) { _notice('Enter an application name.'); return; }
    if (phone.isNotEmpty && (phone.length < 10 || phone.length > 15)) {
      _notice('Enter a valid WhatsApp number with country code, e.g. 919876543210.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiClient.instance.post('/api/v1/settings', data: {
        'key': 'app.branding',
        'value': {'appName': name, 'whatsappNumber': phone, 'logoBase64': _logo, 'faviconBase64': _favicon},
      });
      await _preferences.applyBranding(name: name, whatsapp: phone, logo: _logo, clearLogo: _logo == null, favicon: _favicon, clearFavicon: _favicon == null);
      if (mounted) _notice('Branding saved. The app header and WhatsApp shortcut are updated.');
    } catch (e) {
      if (mounted) _notice('Could not save branding: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _section(String title, String subtitle, IconData icon, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 19),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11)),
        ])),
      ]),
      const SizedBox(height: 18),
      child,
    ]),
  );

  Widget _dropdown(String label, String value, List<String> values, ValueChanged<String?> onChanged) => DropdownButtonFormField<String>(
    value: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: values.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final logoBytes = _logo == null ? null : base64Decode(_logo!);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 36),
      children: [
        Text('Application settings', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        Text('Control your platform identity, support contact and personal workspace appearance.',
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
        const SizedBox(height: 20),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        _section('Application branding', 'These details are stored in your platform settings and shared across the tenant.', Icons.branding_watermark_outlined,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Application name', hintText: 'e.g. NexTrade Pro')),
            const SizedBox(height: 12),
            TextField(controller: _whatsapp, keyboardType: TextInputType.phone, decoration: const InputDecoration(
              labelText: 'WhatsApp support number', hintText: '919876543210',
              helperText: 'Include country code. Digits only are saved; leave blank to hide the support shortcut.',
              prefixIcon: Icon(Icons.chat_rounded),
            )),
            const SizedBox(height: 18),
            Row(children: [
              Container(width: 76, height: 76, alignment: Alignment.center,
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                child: logoBytes == null ? Icon(Icons.candlestick_chart_rounded, size: 34, color: Theme.of(context).colorScheme.primary)
                  : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(Uint8List.fromList(logoBytes), fit: BoxFit.contain, width: 70, height: 70))),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Application logo', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('PNG, JPG or WebP · maximum 60 KB', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  OutlinedButton.icon(onPressed: _chooseLogo, icon: const Icon(Icons.upload_rounded, size: 16), label: const Text('Upload logo')),
                  if (_logo != null) TextButton(onPressed: () => setState(() => _logo = null), child: const Text('Remove')),
                ]),
              ])),
            ]),
            const SizedBox(height: 18),
            const SizedBox(height: 18),
            Row(children: [
              Container(width: 76, height: 76, alignment: Alignment.center,
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                child: _favicon == null ? Icon(Icons.web_asset_rounded, size: 32, color: Theme.of(context).colorScheme.primary)
                  : ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(base64Decode(_favicon!), fit: BoxFit.contain, width: 48, height: 48))),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Browser favicon', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('Separate browser-tab and Apple touch icon · PNG, JPG or WebP · maximum 60 KB', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  OutlinedButton.icon(onPressed: _chooseFavicon, icon: const Icon(Icons.upload_rounded, size: 16), label: const Text('Upload favicon')),
                  if (_favicon != null) TextButton(onPressed: () => setState(() => _favicon = null), child: const Text('Restore default')),
                ]),
              ])),
            ]),
            Align(alignment: Alignment.centerLeft, child: FilledButton.icon(
              onPressed: _saving ? null : _saveBranding,
              icon: _saving ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_rounded, size: 17),
              label: const Text('Save branding'),
            )),
          ]),
        ),
        _section('Workspace appearance', 'Changes apply immediately on this browser and are remembered for your next visit.', Icons.tune_rounded,
          LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxWidth < 650;
            final fields = [
              _dropdown('Font family', _preferences.fontFamily, ['Manrope', 'Inter', 'Roboto', 'Lato', 'Open Sans'], (v) { if (v != null) _preferences.setAppearance(family: v); }),
              _dropdown('Font size', _preferences.fontSize, ['Small', 'Default', 'Large'], (v) { if (v != null) _preferences.setAppearance(size: v); }),
              _dropdown('Layout density', _preferences.layoutDensity, ['Comfortable', 'Compact', 'Spacious'], (v) { if (v != null) _preferences.setAppearance(density: v); }),
            ];
            if (compact) return Column(children: [for (final field in fields) Padding(padding: const EdgeInsets.only(bottom: 12), child: field)]);
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < fields.length; i++) Expanded(child: Padding(padding: EdgeInsets.only(right: i == 2 ? 0 : 12), child: fields[i])),
            ]);
          }),
        ),
        const SizedBox(height: 4),
        Text('Branding is tenant-wide. Font and layout choices are saved locally for the current user/browser.',
          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
      ],
    );
  }
}
