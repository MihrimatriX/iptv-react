import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/pill.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../auth/providers/auth_provider.dart';
import '../../browse/providers/catalog_provider.dart';
import '../../library/providers/library_provider.dart';

final _versionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final themeMode = ref.watch(themeModeProvider);
    final wakeLock = ref.watch(wakeLockEnabledProvider);
    final c = AppColors.of(context);
    final isDemo = auth.isDemo;
    final username = isDemo
        ? 'Demo kullanıcı'
        : (auth.credentials?.username ?? '—');

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 0, 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Ayarlar',
                  style: Theme.of(context).textTheme.displayMedium,
                ),
              ),
              if (isDemo) const Pill(label: 'DEMO'),
            ],
          ),
        ),
        _GroupedSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c.accentMuted,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isDemo ? Icons.science_rounded : Icons.person_rounded,
                      color: c.accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isDemo ? 'Demo modu' : 'Oturum',
                          style: TextStyle(color: c.textTertiary, fontSize: 12),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          username,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 17,
                          ),
                        ),
                        if (isDemo)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Örnek kanallar ve genel HLS test yayınları',
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!isDemo) const _AccountFacts(),
          ],
        ),
        const SizedBox(height: 16),
        _GroupedSection(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text(
                'Görünüm',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Sistem'),
                    icon: Icon(Icons.brightness_auto_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Koyu'),
                    icon: Icon(Icons.dark_mode_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Açık'),
                    icon: Icon(Icons.light_mode_rounded, size: 18),
                  ),
                ],
                selected: {themeMode},
                onSelectionChanged: (set) {
                  ref.read(themeModeProvider.notifier).setMode(set.first);
                },
                style: ButtonStyle(
                  foregroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return Colors.white;
                    }
                    return c.textSecondary;
                  }),
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return c.accent;
                    }
                    return c.surface;
                  }),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _GroupedSection(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.screen_lock_portrait_rounded),
              title: const Text('Ekranı açık tut'),
              subtitle: const Text('Oynatırken ekran kapanmasın'),
              value: wakeLock,
              activeThumbColor: Colors.white,
              activeTrackColor: c.accent,
              onChanged: (v) =>
                  ref.read(wakeLockEnabledProvider.notifier).setEnabled(v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!isDemo)
          _GroupedSection(
            children: [
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Listeleri yenile'),
                subtitle: const Text(
                  'Kanal, film ve dizi listelerini sunucudan tekrar al',
                ),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await ref.read(catalogProvider.notifier).clearCache();
                  ref.invalidate(libraryProvider);
                  ref.invalidate(accountProvider);
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Listeler yenileniyor')),
                  );
                  await ref.read(catalogProvider.notifier).refresh();
                },
              ),
            ],
          ),
        if (!isDemo) const SizedBox(height: 16),
        _GroupedSection(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text(
                'Hakkında',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'AFU IPTV Player ${ref.watch(_versionProvider).value ?? ''}\n'
                'Yalnızca yasal ve kişisel IPTV abonelikleri için tasarlanmıştır.',
                style: TextStyle(
                  color: c.textSecondary,
                  height: 1.45,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _GroupedSection(
          children: [
            if (isDemo)
              ListTile(
                title: Text(
                  'Demodan çık',
                  style: TextStyle(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
                subtitle: const Text(
                  'Demo oturumunu kapatıp Xtream bilgilerinle bağlan',
                ),
                onTap: () => ref.read(authProvider.notifier).logout(),
              )
            else
              ListTile(
                title: Text(
                  'Çıkış yap',
                  style: TextStyle(
                    color: c.danger,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                subtitle: const Text('Kimlik bilgilerini cihazdan sil'),
                onTap: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (context) {
                      final dc = AppColors.of(context);
                      return AlertDialog(
                        backgroundColor: dc.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: dc.border),
                        ),
                        title: const Text('Çıkış yapılsın mı?'),
                        content: const Text(
                          'Kaydedilmiş API bilgilerin silinecek.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Vazgeç'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(
                              'Çıkış yap',
                              style: TextStyle(color: dc.danger),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                  if (confirm == true) {
                    await ref.read(catalogProvider.notifier).clearCache();
                    await ref.read(authProvider.notifier).logout();
                  }
                },
              ),
          ],
        ),
      ],
    );

    return SafeArea(bottom: false, child: body);
  }
}

/// Subscription end, connections and server, as the panel reports them.
class _AccountFacts extends ConsumerWidget {
  const _AccountFacts();

  static String _status(AccountInfo info) =>
      switch (info.status.toLowerCase()) {
        'active' => info.isTrial ? 'Deneme' : 'Aktif',
        'expired' => 'Süresi dolmuş',
        'banned' || 'disabled' => 'Kapatılmış',
        _ => info.status,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AppColors.of(context);
    final account = ref.watch(accountProvider);
    final info = account.value;
    final server = Uri.tryParse(
      ref.watch(authProvider.select((s) => s.credentials?.apiBase)) ?? '',
    );
    final facts = [
      ('Sunucu', server?.authority ?? '—'),
      if (info != null) ...[
        ('Durum', _status(info)),
        (
          'Abonelik bitişi',
          info.expiresAt == null ? 'Süresiz' : formatDate(info.expiresAt!),
        ),
        if (info.maxConnections != null)
          (
            'Bağlantı',
            '${info.activeConnections ?? 0} / ${info.maxConnections}',
          ),
      ] else if (account.hasError)
        ('Durum', 'Bilgi alınamadı'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        children: [
          for (final (label, value) in facts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(
                    label,
                    style: TextStyle(color: c.textTertiary, fontSize: 13),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textPrimary, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupedSection extends StatelessWidget {
  const _GroupedSection({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
