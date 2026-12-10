import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences.dart';
import '../../../l10n/app_localizations.dart';
import 'controller.dart';
import 'formatters.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _keyField = TextEditingController();

  @override
  void dispose() {
    _keyField.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final value = _keyField.text;
    _keyField.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    await ref.read(pulseProvider.notifier).connect(value);
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final state = ref.watch(pulseProvider);
    final controller = ref.read(pulseProvider.notifier);
    final appearance = ref.watch(appearanceProvider);
    final updater = ref.read(appearanceProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: Text(text.settings),
        leading: routeBack(context, () => context.go('/')),
      ),
      body: PageBody(
        children: [
          DropdownButtonFormField<ThemeMode>(
            initialValue: appearance.theme,
            decoration: InputDecoration(labelText: text.appearance),
            items: [
              DropdownMenuItem(
                value: ThemeMode.system,
                child: Text(text.system),
              ),
              DropdownMenuItem(value: ThemeMode.light, child: Text(text.light)),
              DropdownMenuItem(value: ThemeMode.dark, child: Text(text.dark)),
            ],
            onChanged: (value) async {
              if (value != null &&
                  !await updater.setTheme(value) &&
                  context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(text.storage)));
              }
            },
          ),
          const SizedBox(height: 13),
          DropdownButtonFormField<String>(
            initialValue: appearance.language,
            decoration: InputDecoration(labelText: text.language),
            items: const [
              DropdownMenuItem(value: 'en', child: Text('English')),
              DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
            ],
            onChanged: (value) async {
              if (value != null &&
                  !await updater.setLanguage(value) &&
                  context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(text.storage)));
              }
            },
          ),
          const SizedBox(height: 16),
          if (controller.demo)
            SwitchListTile(
              title: Text(text.simulateOffline),
              contentPadding: EdgeInsets.zero,
              value: controller.demoOffline,
              onChanged: state.loading ? null : controller.simulateOffline,
            )
          else ...[
            Text(text.connectKeyHelp),
            if (state.issue case final issue?)
              PulseNotice(errorLabel(text, issue)),
            const SizedBox(height: 8),
            TextField(
              key: const Key('read-access-key'),
              controller: _keyField,
              obscureText: true,
              maxLength: 64,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: text.accessKey,
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            if (state.loading)
              LinearProgressIndicator(semanticsLabel: text.loading),
            FilledButton(
              key: const Key('connect-action'),
              onPressed: state.loading ? null : _connect,
              child: Text(text.connect),
            ),
            if (state.session?.key != null)
              TextButton(
                onPressed: state.loading ? null : controller.disconnect,
                child: Text(text.disconnect),
              ),
          ],
        ],
      ),
    );
  }
}
