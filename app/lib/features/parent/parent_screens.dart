import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/theme.dart';
import '../../data/api/auth_api.dart';
import '../../data/auth/session.dart';
import '../../data/children_repository.dart';
import '../../data/content/content_repository.dart';
import '../../data/db/database.dart';
import '../../data/sync/sync_api.dart';
import '../../data/sync/sync_service.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/guide.dart';
import '../../shared/motion.dart';
import '../activity/engine/preferences.dart';
import '../activity/engine/presentation.dart';
import '../child/child_screens.dart';
import '../child/play_time.dart';
import 'sync_status.dart';

/// Grown-ups area frame: a plain app bar and a "back to playing" exit.
class _ParentFrame extends StatelessWidget {
  const _ParentFrame({required this.title, required this.body, this.back, this.actions, this.fab});

  final String title;
  final Widget body;
  final String? back;
  final List<Widget>? actions;
  final Widget? fab;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: back == null ? null : BackButton(onPressed: () => context.go(back!)),
          actions: actions,
        ),
        floatingActionButton: fab,
        body: SafeArea(child: body),
      );
}

String ageLabel(String a) => '${a.replaceAll('-', '–')} years';

// ---------------------------------------------------------------------------

class ChildrenListScreen extends ConsumerWidget {
  const ChildrenListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = ref.watch(childrenProvider).value ?? const <ChildRow>[];
    final text = Theme.of(context).textTheme;
    return _ParentFrame(
      title: 'Grown-ups',
      actions: [
        IconButton(
          key: const ValueKey('account'),
          tooltip: 'Account',
          icon: const Icon(Icons.manage_accounts_outlined),
          onPressed: () => context.go('/parent/account'),
        ),
      ],
      fab: FloatingActionButton.extended(
        key: const ValueKey('add-child'),
        onPressed: () => context.go('/parent/add'),
        icon: const Icon(Icons.add),
        label: const Text('Add a child'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AkSizes.pagePadding, 8, AkSizes.pagePadding, 100),
        children: [
          const Padding(padding: EdgeInsets.only(bottom: 12), child: SyncStatusLine()),
          if (children.isEmpty) ...[
            const SizedBox(height: 24),
            const Center(child: GuideBuddy(size: 110)),
            const SizedBox(height: 16),
            Text('Add your first child to start playing.', style: text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('A nickname and an age range are all we need.', textAlign: TextAlign.center, style: text.bodyLarge),
          ],
          for (final c in children)
            Card(
              key: ValueKey('child-card-${c.id}'),
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Image.asset(avatarAsset(c.avatarId), width: 64, height: 64),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.nickname, style: text.titleLarge),
                              Text(ageLabel(c.ageRange), style: text.bodyMedium!.copyWith(color: AkColors.inkSoft)),
                            ],
                          ),
                        ),
                        IconButton(
                          key: ValueKey('progress-${c.id}'),
                          tooltip: 'Progress',
                          icon: const Icon(Icons.insights_outlined),
                          onPressed: () => context.go('/parent/child/${c.id}/progress'),
                        ),
                        IconButton(
                          key: ValueKey('edit-${c.id}'),
                          tooltip: 'Edit profile',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => context.go('/parent/child/${c.id}'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: ValueKey('settings-${c.id}'),
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                            icon: const Icon(Icons.tune),
                            label: const Text('Settings'),
                            onPressed: () => context.go('/parent/child/${c.id}/settings'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            key: ValueKey('play-${c.id}'),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Start playing'),
                            onPressed: () {
                              ref.read(playTimeProvider.notifier).restart();
                              context.go(ChildRoutes.world(c.id));
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// Add or edit a child: nickname, age range, animal picture. Nothing else (data minimisation).
class ChildEditScreen extends ConsumerStatefulWidget {
  const ChildEditScreen({super.key, this.childId});

  final String? childId;

  @override
  ConsumerState<ChildEditScreen> createState() => _ChildEditScreenState();
}

class _ChildEditScreenState extends ConsumerState<ChildEditScreen> {
  final _nickname = TextEditingController();
  String? _age;
  String _avatar = avatars.first;
  bool _loaded = false;
  String? _error;

  bool get _isNew => widget.childId == null;

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nickname.text.trim();
    if (name.isEmpty || _age == null) {
      setState(() => _error = name.isEmpty ? 'Add a nickname.' : 'Choose an age range.');
      return;
    }
    final repo = ref.read(childrenRepositoryProvider);
    if (_isNew) {
      await repo.create(nickname: name, ageRange: _age!, avatarId: _avatar);
    } else {
      await repo.update(widget.childId!, nickname: name, ageRange: _age!, avatarId: _avatar);
    }
    if (mounted) context.go('/parent');
  }

  Future<void> _delete(ChildRow c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${c.nickname}?'),
        content: const Text(
            "This removes the profile and all its play history from this phone. It can't be undone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('confirm-delete'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(childrenRepositoryProvider).delete(c.id);
      if (mounted) context.go('/parent');
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = _isNew ? null : ref.watch(childProvider(widget.childId!)).value;
    if (!_isNew && existing != null && !_loaded) {
      _loaded = true;
      _nickname.text = existing.nickname;
      _age = existing.ageRange;
      _avatar = existing.avatarId;
    }
    final text = Theme.of(context).textTheme;
    return _ParentFrame(
      title: _isNew ? 'Add a child' : 'Edit profile',
      back: '/parent',
      body: ListView(
        padding: const EdgeInsets.all(AkSizes.pagePadding),
        children: [
          TextField(
            key: const ValueKey('nickname'),
            controller: _nickname,
            maxLength: 30,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nickname',
              helperText: "A nickname is enough. Please don't use a full name.",
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text('Age', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final a in ageRanges)
                ChoiceChip(
                  key: ValueKey('age-$a'),
                  label: Text(ageLabel(a)),
                  selected: _age == a,
                  onSelected: (_) => setState(() => _age = a),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Picture', style: text.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final a in avatars)
                GestureDetector(
                  key: ValueKey('avatar-$a'),
                  onTap: () => setState(() => _avatar = a),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 76,
                    height: 76,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _avatar == a ? AkColors.sunshine.withValues(alpha: 0.35) : AkColors.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _avatar == a ? AkColors.sunshine : const Color(0xFFEADBC8), width: 3),
                    ),
                    child: Semantics(label: a, selected: _avatar == a, child: Image.asset(avatarAsset(a))),
                  ),
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_error!, key: const ValueKey('form-error'), style: TextStyle(color: Colors.red.shade800)),
            ),
          const SizedBox(height: 24),
          FilledButton(key: const ValueKey('save-child'), onPressed: _save, child: const Text('Save')),
          if (existing != null) ...[
            const SizedBox(height: 32),
            TextButton.icon(
              key: const ValueKey('delete-child'),
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade800),
              icon: const Icon(Icons.delete_outline),
              label: Text('Delete ${existing.nickname}'),
              onPressed: () => _delete(existing),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// The child's settings (design §6.1) with a live preview, in plain words.
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key, required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final child = ref.watch(childProvider(childId)).value;
    final p = ref.watch(prefsProvider(childId)).value;
    if (child == null || p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    void set(ChildPrefs n) => ref.read(childrenRepositoryProvider).savePrefs(childId, n);
    final text = Theme.of(context).textTheme;
    return _ParentFrame(
      title: "${child.nickname}'s settings",
      back: '/parent',
      body: ListView(
        padding: const EdgeInsets.all(AkSizes.pagePadding),
        children: [
          _LivePreview(prefs: p),
          const SizedBox(height: 8),
          Text('Changes save straight away and apply next time an activity starts.',
              style: text.bodySmall!.copyWith(color: AkColors.inkSoft)),
          _PrefChoice('How hard', 'Easier gives more support and fewer choices.', Difficulty.values, p.difficulty,
              (v) => set(p.copyWith(difficulty: v)), (v) => switch (v) {
                    Difficulty.supported => 'Easier',
                    Difficulty.standard => 'Standard',
                    Difficulty.advanced => 'Harder',
                  }),
          _PrefChoice<int?>('Pictures to choose from', 'Automatic follows "How hard".', const [null, 2, 3, 4],
              p.choiceCount, (v) => set(p.copyWith(choiceCount: () => v)), (v) => v?.toString() ?? 'Automatic'),
          _PrefChoice('Instructions', 'Spoken, shown as words, or both.', Channel.values, p.instructions,
              (v) => set(p.copyWith(instructions: v)), _channel),
          _PrefChoice('Praise and help', 'How Tembo responds.', Channel.values, p.feedback,
              (v) => set(p.copyWith(feedback: v)), _channel),
          _PrefChoice('Sounds', 'Tap and celebration sounds. Voices are not affected.', SoundLevel.values,
              p.soundEffects, (v) => set(p.copyWith(soundEffects: v)), (v) => switch (v) {
                    SoundLevel.normal => 'Normal',
                    SoundLevel.reduced => 'Quieter',
                    SoundLevel.muted => 'Off',
                  }),
          _PrefChoice('Movement', 'Calm or still for children sensitive to motion.', MotionLevel.values, p.animations,
              (v) => set(p.copyWith(animations: v)), (v) => switch (v) {
                    MotionLevel.normal => 'Normal',
                    MotionLevel.reduced => 'Calm',
                    MotionLevel.off => 'Still',
                  }),
          _PrefChoice('How to answer', 'Tapping is easiest for little hands.', Interaction.values, p.interaction,
              (v) => set(p.copyWith(interaction: v)), (v) => v == Interaction.tap ? 'Tap' : 'Drag'),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const ValueKey('pref-auto-adapt'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Step up help automatically'),
            subtitle: const Text('Fewer choices, then a demonstration, if a child keeps trying. Off: hints only.'),
            value: p.autoAdapt,
            onChanged: (v) => set(p.copyWith(autoAdapt: v)),
          ),
        ],
      ),
    );
  }

  static String _channel(Channel c) => switch (c) {
        Channel.both => 'Spoken + shown',
        Channel.audio => 'Spoken only',
        Channel.visual => 'Shown only',
      };
}

class _PrefChoice<T> extends StatelessWidget {
  const _PrefChoice(this.label, this.help, this.values, this.selected, this.onChanged, this.name);

  final String label;
  final String help;
  final List<T> values;
  final T selected;
  final ValueChanged<T> onChanged;
  final String Function(T) name;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.titleMedium),
          Text(help, style: text.bodySmall!.copyWith(color: AkColors.inkSoft)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final v in values)
                ChoiceChip(
                  key: ValueKey('pref-$label-${name(v)}'),
                  label: Text(name(v)),
                  selected: v == selected,
                  onSelected: (_) => onChanged(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A small, live version of a match screen that follows the settings:
/// number of pictures, words shown or not, calm or still movement, sound level.
class _LivePreview extends ConsumerWidget {
  const _LivePreview({required this.prefs});

  final ChildPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = PresentationConfig.from(prefs, systemReduceMotion: false);
    final bundle = ref.watch(contentProvider).value;
    final pics = ['elephant', 'lion', 'giraffe', 'zebra'].take(cfg.choicesShown);
    return MotionScope(
      level: cfg.motion,
      child: Container(
        key: const ValueKey('live-preview'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AkColors.sunshine.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(AkSizes.radius),
          border: Border.all(color: AkColors.sunshine, width: 3),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const GuideBuddy(size: 56),
                const SizedBox(width: 6),
                Expanded(
                  child: SpeechBubble(
                    text: 'Find the elephant',
                    visible: cfg.instructions.hasVisual,
                    onReplay: () => ref.read(audioProvider).voice(cfg.instructions.hasAudio ? 'audio/en/elephant.wav' : null),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final (i, a) in pics.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Pulse(
                      active: i == 0,
                      radius: 16,
                      child: Container(
                        width: 58,
                        height: 58,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AkColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AkColors.accentFor(a), width: 3),
                        ),
                        child: bundle == null ? null : AkImage('images/animals/$a.png', label: a),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              key: const ValueKey('preview-sound'),
              icon: const Icon(Icons.volume_up_outlined),
              label: Text(prefs.soundEffects == SoundLevel.muted ? 'Sounds are off' : 'Try the sound'),
              onPressed: () => ref.read(audioProvider).sfx(Sfx.correct, volume: cfg.soundVolume),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  String? _message;

  Future<String?> _askPassword({required String title, required String body, required String action, bool danger = false}) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(body),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('confirm-password'),
              controller: ctrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('confirm-action'),
            style: danger ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700) : null,
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<void> _relogin() async {
    final session = ref.read(sessionProvider);
    final pw = await _askPassword(title: 'Log in again', body: 'For backup to continue.', action: 'Log in');
    if (pw == null || pw.isEmpty) return;
    try {
      await session.login(session.email!, pw);
      setState(() => _message = null);
      await ref.read(syncServiceProvider).syncNow();
    } on ApiException catch (e) {
      setState(() => _message = e.friendly);
    }
  }

  Future<void> _deleteAccount() async {
    final pw = await _askPassword(
      title: 'Delete account?',
      body: 'This permanently deletes your account, every child profile and all play history, on our '
          "server and on this phone. It can't be undone.",
      action: 'Delete everything',
      danger: true,
    );
    if (pw == null || pw.isEmpty) return;
    final session = ref.read(sessionProvider);
    try {
      await session.authorized((t) => ref.read(syncApiProvider).deleteAccount(t, pw));
      await ref.read(childrenRepositoryProvider).wipeLocal();
      await session.clearLocal();
    } on ApiException catch (e) {
      setState(() => _message = e.code == 'invalid_credentials' ? 'That password isn\'t right.' : e.friendly);
    }
  }

  Future<void> _logout() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
            "Keep the children and their play on this phone, or remove them? Anything not yet backed up "
            "can't be recovered after removing."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(key: const ValueKey('logout-remove'), onPressed: () => Navigator.pop(ctx, 'remove'), child: const Text('Remove')),
          FilledButton(key: const ValueKey('logout-keep'), onPressed: () => Navigator.pop(ctx, 'keep'), child: const Text('Keep')),
        ],
      ),
    );
    if (choice == null) return;
    // Back up first, so "remove" loses as little as possible.
    await ref.read(syncServiceProvider).syncNow();
    if (choice == 'remove') await ref.read(childrenRepositoryProvider).wipeLocal();
    await ref.read(sessionProvider).logout();
  }

  /// Test mode only: remove every test profile and play record, back to the welcome screen.
  Future<void> _startOver() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove test data?'),
        content: const Text(
            "This removes every child and all play from this phone and leaves test mode. It can't be undone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('confirm-start-over'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(childrenRepositoryProvider).wipeLocal();
    await ref.read(sessionProvider).clearLocal();
  }

  Widget _testModeBody(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _ParentFrame(
      title: 'Account',
      back: '/parent',
      body: ListView(
        padding: const EdgeInsets.all(AkSizes.pagePadding),
        children: [
          const TestModeNotice(),
          const SizedBox(height: 32),
          Text('Start over', style: text.titleMedium),
          const Text('Remove the test children and their play from this phone.'),
          const SizedBox(height: 8),
          TextButton.icon(
            key: const ValueKey('start-over'),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade800, alignment: Alignment.centerLeft),
            icon: const Icon(Icons.delete_sweep_outlined),
            label: const Text('Remove test data'),
            onPressed: _startOver,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session.testMode) return _testModeBody(context);
    final sync = ref.watch(syncServiceProvider);
    final text = Theme.of(context).textTheme;
    return _ParentFrame(
      title: 'Account',
      back: '/parent',
      body: ListView(
        padding: const EdgeInsets.all(AkSizes.pagePadding),
        children: [
          Text('Signed in as', style: text.bodyMedium!.copyWith(color: AkColors.inkSoft)),
          Text(session.email ?? '', style: text.titleLarge),
          const SizedBox(height: 24),
          Text('Backup', style: text.titleMedium),
          const SizedBox(height: 4),
          const SyncStatusLine(),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: Listenable.merge([sync, session]),
            builder: (context, _) => session.needsLogin
                ? FilledButton.icon(
                    key: const ValueKey('relogin'),
                    icon: const Icon(Icons.login),
                    label: const Text('Log in again'),
                    onPressed: _relogin,
                  )
                : OutlinedButton.icon(
                    key: const ValueKey('sync-now'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Back up now'),
                    onPressed: sync.running ? null : () => sync.syncNow(),
                  ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!, key: const ValueKey('account-message'), style: TextStyle(color: Colors.red.shade800)),
            ),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            key: const ValueKey('logout'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
            onPressed: _logout,
          ),
          const SizedBox(height: 32),
          Text('Your data', style: text.titleMedium),
          const Text('You can delete your account and everything in it at any time.'),
          const SizedBox(height: 8),
          TextButton.icon(
            key: const ValueKey('delete-account'),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade800, alignment: Alignment.centerLeft),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete account and all data'),
            onPressed: _deleteAccount,
          ),
        ],
      ),
    );
  }
}