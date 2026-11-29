import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/categories.dart';
import '../../data/category_providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/glass.dart';
import '../../widgets/avatar.dart';
import '../../widgets/category_disc.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';

/// Where the user owns their categories.
///
/// The nine Hisplit ships with are a starting point, not a rule: somebody who
/// spends on rent, a scooter and a parent's medicines should see those words
/// in their own ledger. Renaming keeps the id, so every spend already filed
/// under a category follows the new name with nothing to migrate.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final set = ref.watch(categoriesProvider);
    final usage = ref.watch(categoryUsageProvider).value ?? const <String, int>{};
    final active = set.active;
    final archived = set.archived;

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screenPad, MediaQuery.paddingOf(context).top + 14, Space.screenPad, 40),
        children: [
          Row(children: [
            CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop()),
          ]),
          const SizedBox(height: 14),
          Text('Categories', style: t.headlineMedium),
          const SizedBox(height: 6),
          Text(
            'Rename these to the words you actually use. A rename keeps every '
            'spend already filed under it, and your budgets follow too.',
            style: t.bodyMedium?.copyWith(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 18),
          for (final (i, cat) in active.indexed)
            RiseIn(
              delay: RiseIn.step(i),
              child: _CategoryRow(category: cat, set: set, spends: usage[cat.id] ?? 0),
            ),
          const SizedBox(height: Space.sm),
          Pressable(
            onTap: () => _edit(context, ref, null, set),
            semanticLabel: 'Add a category',
            child: Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.row),
                border: Border.all(color: c.borderSubtle),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.add_rounded, size: 20, color: c.text),
                const SizedBox(width: 8),
                Text('Add a category', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
          if (archived.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text('Archived', style: t.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Out of every picker. The spends already filed under them keep '
              'their name, so nothing in your history changed.',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 12),
            for (final cat in archived) _CategoryRow(category: cat, set: set, spends: usage[cat.id] ?? 0),
          ],
        ],
      ),
    );
  }
}

Future<void> _edit(BuildContext context, WidgetRef ref, Category? existing, CategorySet set) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (_) => GlassSheet(child: _EditSheet(existing: existing, set: set)),
    );

class _CategoryRow extends ConsumerWidget {
  const _CategoryRow({required this.category, required this.set, required this.spends});

  final Category category;
  final CategorySet set;

  /// How many payments are filed here. Said on the row rather than hidden
  /// one tap in, because it is the fact that makes renaming or archiving a
  /// decision instead of a guess.
  final int spends;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Pressable(
        onTap: () => _edit(context, ref, category, set),
        semanticLabel: 'Edit ${category.name}',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(Radii.row)),
          child: Row(children: [
            Opacity(opacity: category.archived ? 0.45 : 1, child: CategoryDisc(category: category, size: 38)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  category.name,
                  style: t.bodyLarge?.copyWith(color: category.archived ? c.textSecondary : c.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  spends > 0
                      ? (spends == 1 ? '1 payment' : '$spends payments')
                      : category.builtIn
                          ? 'Nothing yet · Hisplit files payments here'
                          : 'Nothing filed here yet',
                  style: t.bodySmall?.copyWith(color: c.textTertiary),
                ),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: c.textTertiary),
          ]),
        ),
      ),
    );
  }
}

class _EditSheet extends ConsumerStatefulWidget {
  const _EditSheet({required this.existing, required this.set});

  final Category? existing;
  final CategorySet set;

  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.existing?.name ?? '');
  late String _swatch = widget.existing?.swatchId ?? _firstUnusedSwatch();
  String? _error;
  bool _busy = false;
  int? _usage;

  bool get _isNew => widget.existing == null;

  /// A new category should not arrive wearing a colour three others already
  /// wear; the disc is how the user tells them apart at a glance.
  String _firstUnusedSwatch() {
    final taken = {for (final c in widget.set.all) c.swatchId};
    return CategorySwatch.all.firstWhere((s) => !taken.contains(s.id), orElse: () => CategorySwatch.all.first).id;
  }

  @override
  void initState() {
    super.initState();
    final id = widget.existing?.id;
    if (id != null) {
      ref.read(categoryRepositoryProvider).usageCount(id).then((n) {
        if (mounted) setState(() => _usage = n);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Give it a name.');
    if (!widget.set.nameIsFree(name, except: widget.existing?.id)) {
      return setState(() => _error = 'You already have a category called that.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(categoryRepositoryProvider);
    if (_isNew) {
      await repo.add(name: name, swatchId: _swatch);
    } else {
      await repo.edit(widget.existing!.id, name: name, swatchId: _swatch);
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// Only ever offered when nothing is filed here, so there is no history
  /// to lose and nothing to warn about.
  Future<void> _delete() async {
    setState(() => _busy = true);
    await ref.read(categoryRepositoryProvider).deleteIfUnused(widget.existing!.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleArchive() async {
    final cat = widget.existing!;
    setState(() => _busy = true);
    await ref.read(categoryRepositoryProvider).setArchived(cat.id, !cat.archived);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final preview = Category(
      id: widget.existing?.id ?? 'preview',
      name: _name.text.trim().isEmpty ? 'New' : _name.text.trim(),
      mark: Category.markFor(_name.text.trim().isEmpty ? 'New' : _name.text.trim()),
      swatchId: _swatch,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.screenPad,
        10,
        Space.screenPad,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(width: 36, height: 4, decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(4))),
          ),
          const SizedBox(height: 18),
          Row(children: [
            CategoryDisc(category: preview, size: 48),
            const SizedBox(width: 14),
            Expanded(child: Text(_isNew ? 'New category' : 'Edit category', style: t.headlineSmall)),
          ]),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            autofocus: _isNew,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: _isNew ? null : 'The spends already filed here keep this category.',
              errorText: _error,
              filled: true,
              fillColor: c.surfaceMuted,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.button), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 18),
          Text('Colour', style: t.titleSmall),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final s in CategorySwatch.all)
              Pressable(
                onTap: () => setState(() => _swatch = s.id),
                semanticLabel: '${s.name}${_swatch == s.id ? ', selected' : ''}',
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: s.tint,
                    shape: BoxShape.circle,
                    border: Border.all(color: _swatch == s.id ? c.ink : Colors.transparent, width: 2.5),
                  ),
                  alignment: Alignment.center,
                  child: _swatch == s.id ? Icon(Icons.check_rounded, size: 20, color: s.ink) : null,
                ),
              ),
          ]),
          const SizedBox(height: 22),
          Pressable(
            onTap: _busy ? null : _save,
            semanticLabel: _isNew ? 'Add category' : 'Save category',
            child: Container(
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: _busy ? c.borderSubtle : c.ink, borderRadius: BorderRadius.circular(Radii.button)),
              child: Text(
                _busy ? 'Saving…' : (_isNew ? 'Add category' : 'Save'),
                style: t.labelLarge?.copyWith(color: _busy ? c.textSecondary : c.onInk),
              ),
            ),
          ),
          // Nothing filed here and not one of the nine: this one can simply
          // go, rather than living in the archived list for ever.
          if (!_isNew && !widget.existing!.builtIn && _usage == 0) ...[
            const SizedBox(height: 14),
            Text(
              'Nothing is filed here, so removing it changes nothing in your ledger.',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Pressable(
              onTap: _busy ? null : _delete,
              semanticLabel: 'Remove ${widget.existing!.name}',
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text('Remove it', style: t.bodyMedium?.copyWith(color: c.warn, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ] else if (!_isNew && widget.existing!.canArchive) ...[
            const SizedBox(height: 14),
            Text(
              widget.existing!.archived
                  ? 'Bringing it back puts it in the pickers again.'
                  : _usage == null
                      ? 'Archiving takes it out of the pickers.'
                      : _usage == 0
                          ? 'Nothing is filed here, so archiving changes nothing in your ledger.'
                          : 'Archiving takes it out of the pickers. The ${_usage == 1 ? '1 spend' : '$_usage spends'} '
                              'already filed here keep it, so your history does not change.',
              style: t.bodySmall?.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Pressable(
              onTap: _busy ? null : _toggleArchive,
              semanticLabel: widget.existing!.archived ? 'Bring back ${widget.existing!.name}' : 'Archive ${widget.existing!.name}',
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(
                    widget.existing!.archived ? 'Bring it back' : 'Archive',
                    style: t.bodyMedium?.copyWith(color: widget.existing!.archived ? c.text : c.warn, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
