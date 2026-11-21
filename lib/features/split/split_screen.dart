import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/categories.dart';
import '../../core/money.dart';
import '../../core/split_math.dart';
import '../../data/db/database.dart';
import '../../data/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/avatar.dart';
import '../../widgets/motion.dart';
import '../../widgets/pressable.dart';
import '../people/people_sheets.dart';
import 'split_done_screen.dart';

/// Split a payment. With [txn] the user paid it (from SMS or cash); without
/// it, the user describes the bill and says who paid.
class SplitScreen extends ConsumerStatefulWidget {
  const SplitScreen({super.key, this.txn, this.withPersonId});
  final Txn? txn;
  final int? withPersonId;

  @override
  ConsumerState<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends ConsumerState<SplitScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  int? _payer; // null: the user
  int? _groupId;
  late final Set<int?> _in = {null, if (widget.withPersonId != null) widget.withPersonId};
  SplitMethod _method = SplitMethod.equal;
  final _values = <int?, TextEditingController>{};
  bool _saving = false;

  Txn? get _txn => widget.txn;

  Paise get _total {
    if (_txn != null) return _txn!.amountPaise;
    final v = double.tryParse(_amount.text.replaceAll(',', ''));
    return v == null || v <= 0 ? 0 : rupees(v);
  }

  TextEditingController _valueFor(int? id) => _values.putIfAbsent(id, () => TextEditingController()..addListener(() => setState(() {})));

  int _parsedValue(int? id) {
    final raw = _values[id]?.text.replaceAll(',', '') ?? '';
    final v = double.tryParse(raw) ?? 0;
    return switch (_method) {
      SplitMethod.amounts => rupees(v),
      SplitMethod.percent => (v * 100).round(), // basis points
      SplitMethod.shares => v.round(),
      SplitMethod.equal => 0,
    };
  }

  List<int?> get _order => [null, ..._in.whereType<int>()];

  SplitResult get _result => splitBill(
        total: _total,
        method: _method,
        people: [for (final id in _order) if (_in.contains(id)) SplitInput(personId: id, value: _parsedValue(id))],
      );

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _toggle(int? id) => setState(() {
        _groupId = null;
        _in.contains(id) ? _in.remove(id) : _in.add(id);
      });

  void _pickGroup(int groupId, List<int> members) => setState(() {
        _groupId = groupId;
        _in
          ..clear()
          ..add(null)
          ..addAll(members);
      });

  void _setMethod(SplitMethod m) => setState(() {
        _method = m;
        for (final c in _values.values) {
          c.clear();
        }
        if (m == SplitMethod.shares) {
          for (final id in _in) {
            _valueFor(id).text = '1';
          }
        }
      });

  String? get _blocker {
    if (_txn == null && _title.text.trim().isEmpty) return 'Say what it was for';
    if (_total <= 0) return 'Enter the amount';
    final others = _in.whereType<int>().toList();
    if (_payer == null && others.isEmpty) return 'Pick who you split it with';
    if (_payer != null && !_in.contains(null)) return 'Include yourself, or nothing is owed';
    return _result.error;
  }

  Future<void> _confirm(List<PeopleData> people) async {
    final r = _result;
    if (_blocker != null || _saving) return;
    setState(() => _saving = true);
    final title = _txn?.payee ?? _title.text.trim();
    await ref.read(splitsRepositoryProvider).createSplit(
          txn: _txn,
          title: _txn == null ? title : '',
          total: _total,
          method: _method,
          result: r,
          payerPersonId: _payer,
          groupId: _groupId,
        );
    if (!mounted) return;
    final byId = {for (final p in people) p.id: p};
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => SplitDoneScreen(
        title: title,
        payer: _payer == null ? null : byId[_payer],
        myShare: r.mine,
        shares: [
          for (final e in r.shares.entries)
            if (e.key != null && e.value > 0 && byId[e.key] != null) (byId[e.key]!, e.value),
        ],
        fromTxn: _txn != null,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    final groups = ref.watch(groupsProvider).value ?? const [];
    final byId = {for (final p in people) p.id: p};
    final r = _result;
    final blocker = _blocker;
    final payerName = _payer == null ? null : byId[_payer]?.name.split(' ').first;
    final count = _in.length;

    final headline = _payer == null
        ? ('You get back', r.isValid ? r.others : 0, c.good)
        : ('You owe ${payerName ?? 'them'}', r.isValid ? r.mine : 0, c.bad);

    // The bill as one divided whole, re-proportioning as the split is built:
    // your own share is the ink one, so you can see your part grow or shrink
    // without reading a single number.
    final spine = <SpinePart>[
      for (final id in _in)
        if ((r.shares[id] ?? 0) > 0)
          SpinePart(
            value: r.shares[id]!,
            // Each further person is a step lighter, and the ladder stops
            // rather than wrapping: with `% 3` the fourth person came back
            // at full strength and read as the first one again.
            color: id == null
                ? c.ink
                : c.brand.withValues(alpha: 1 - (((_in.toList().indexOf(id) - 1).clamp(0, 3)) * 0.18)),
            label: '${id == null ? 'You' : (byId[id]?.name.split(' ').first ?? 'Friend')} ${formatInr(r.shares[id]!)}',
          ),
    ];

    return Scaffold(
      body: Stack(children: [
        ListView(
          padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 14, 0, 140),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.screenPad - 4),
              child: Row(children: [CircleIconButton(icon: Icons.chevron_left_rounded, label: 'Back', onTap: () => Navigator.of(context).pop())]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screenPad, 14, Space.screenPad, 16),
              child: Text('Split bill', style: t.headlineMedium),
            ),
            // The two cards, with the split mark on the seam between them. It
            // hangs off the second card so it never covers inputs in the first.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
              child: Column(children: [
                _Card(child: _txn != null ? _PaidCard(txn: _txn!) : _manualInputs(people, t, c)),
                const SizedBox(height: 6),
                Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                  _Card(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(headline.$1, style: t.bodySmall),
                      CountUpMoney(
                        amount: headline.$2,
                        duration: const Duration(milliseconds: 340),
                        style: t.displaySmall?.copyWith(fontSize: 32, color: headline.$3),
                      ),
                      Text(
                        count <= 1
                            ? 'Just you so far'
                            : (_method == SplitMethod.equal && r.isValid ? '$count people · ${formatInr(r.shares.values.first)} each' : '$count people'),
                        style: t.bodySmall,
                      ),
                      if (spine.length > 1) ...[
                        const SizedBox(height: 16),
                        SpineBar(parts: spine, height: 12),
                        const SizedBox(height: 8),
                        Text(
                          'Your share is the dark one',
                          style: t.bodySmall?.copyWith(color: c.textTertiary),
                        ),
                      ],
                    ]),
                  ),
                  Positioned(
                    top: -29,
                    child: IgnorePointer(
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: c.brand,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.bg, width: 5),
                          boxShadow: [BoxShadow(color: c.brand.withValues(alpha: .45), blurRadius: 18, offset: const Offset(0, 8), spreadRadius: -6)],
                        ),
                        child: Icon(Icons.call_split_rounded, color: c.onBrand, size: 22),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
            if (groups.isNotEmpty) ...[
              const _Label('Pick a group'),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
                  children: [
                    for (final g in groups)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(g.group.name),
                          selected: _groupId == g.group.id,
                          showCheckmark: false,
                          labelStyle: TextStyle(color: _groupId == g.group.id ? c.onInk : c.text, fontWeight: FontWeight.w600),
                          selectedColor: c.ink,
                          backgroundColor: c.surface,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          onSelected: (_) => _pickGroup(g.group.id, [for (final m in g.members) m.id]),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const _Label('Split with'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _YouChip(selected: _in.contains(null), onTap: () => _toggle(null)),
                const SizedBox(height: 8),
                PeoplePicker(
                  people: people,
                  selected: _in.whereType<int>().toSet(),
                  onToggle: (id) => _toggle(id),
                  onAdded: (id) => setState(() => _in.add(id)),
                ),
              ]),
            ),
            const _Label('How'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.cardInset),
              child: _MethodTabs(method: _method, onChanged: _setMethod),
            ),
            if (_method != SplitMethod.equal)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.cardInset, Space.sm, Space.cardInset, 0),
                child: _Card(
                  child: Column(children: [
                    for (final id in _order)
                      if (_in.contains(id))
                        _ValueRow(
                          name: id == null ? 'You' : (byId[id]?.name ?? '?'),
                          avatar: id == null ? const PersonAvatar(name: 'You', you: true, size: 36) : PersonAvatar(name: byId[id]?.name ?? '?', seed: id, size: 36),
                          method: _method,
                          controller: _valueFor(id),
                          resolved: r.shares[id],
                        ),
                  ]),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screenPad, 12, Space.screenPad, 0),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: blocker == null
                    ? const SizedBox.shrink()
                    : Text(blocker, key: ValueKey(blocker), style: t.bodySmall?.copyWith(color: c.bad, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(Space.cardInset, 14, Space.cardInset, MediaQuery.paddingOf(context).bottom + 14),
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [c.bg, c.bg, c.bg.withValues(alpha: 0)], stops: const [0, .7, 1])),
            child: SheetButton(
              // The reason sits on the button itself: the line above can scroll out of view.
              label: blocker ?? (_saving ? 'Splitting…' : 'Confirm split'),
              onTap: blocker == null && !_saving ? () => _confirm(people) : null,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _manualInputs(List<PeopleData> people, TextTheme t, HisplitColors c) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: _title,
        textCapitalization: TextCapitalization.sentences,
        style: t.bodyLarge,
        decoration: const InputDecoration(hintText: 'What was it for?', border: InputBorder.none, isDense: true),
        onChanged: (_) => setState(() {}),
      ),
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        style: t.displaySmall?.copyWith(fontSize: 32),
        decoration: InputDecoration(prefixText: '₹ ', prefixStyle: t.displaySmall?.copyWith(fontSize: 32, color: c.textSecondary), hintText: '0', border: InputBorder.none, isDense: true),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      Text('Paid by', style: t.bodySmall),
      const SizedBox(height: 6),
      SizedBox(
        height: 40,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final (id, name) in [(null as int?, 'You'), for (final p in people) (p.id as int?, p.name.split(' ').first)])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(name),
                selected: _payer == id,
                showCheckmark: false,
                labelStyle: TextStyle(color: _payer == id ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 13),
                selectedColor: c.ink,
                backgroundColor: c.surfaceMuted,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                onSelected: (_) => setState(() {
                  _payer = id;
                  if (id != null) _in.add(id);
                }),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 14), // room for the split mark on the seam below
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(color: context.colors.surface, borderRadius: BorderRadius.circular(Radii.tile)),
        child: child,
      );
}

class _PaidCard extends StatelessWidget {
  const _PaidCard({required this.txn});
  final Txn txn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cat = SpendCategory.fromId(txn.category);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(5, 5, 10, 5),
          decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(color: cat.tint, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(cat.mark, style: TextStyle(color: cat.ink, fontSize: 9.5, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Text(txn.payee, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
        ),
        const Spacer(),
        Text(DateFormat('d MMM, h:mm a').format(txn.occurredAt), style: t.bodySmall?.copyWith(fontSize: 12)),
      ]),
      const SizedBox(height: 14),
      Text(txn.accountMask != null ? 'You paid from ${txn.bank ?? 'your account'} ••${txn.accountMask}' : 'You paid', style: t.bodySmall),
      Text(formatInr(txn.amountPaise), style: t.displaySmall?.copyWith(fontSize: 32)),
    ]);
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.screenPad, 22, Space.screenPad, 10),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _YouChip extends StatelessWidget {
  const _YouChip({required this.selected, required this.onTap});
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      child: Pressable(
        onTap: onTap,
        semanticLabel: 'You',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          padding: const EdgeInsets.fromLTRB(6, 0, 14, 0),
          decoration: BoxDecoration(
            color: selected ? c.ink : c.surface,
            border: Border.all(color: selected ? c.ink : c.borderSubtle),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Opacity(opacity: selected ? 1 : .5, child: const PersonAvatar(name: 'You', you: true, size: 32)),
            const SizedBox(width: 8),
            Text(selected ? 'You\'re in' : 'You\'re out', style: TextStyle(color: selected ? c.onInk : c.text, fontWeight: FontWeight.w600, fontSize: 14)),
          ]),
        ),
      ),
    );
  }
}

class _MethodTabs extends StatelessWidget {
  const _MethodTabs({required this.method, required this.onChanged});
  final SplitMethod method;
  final ValueChanged<SplitMethod> onChanged;

  static const _labels = {SplitMethod.equal: 'Equally', SplitMethod.amounts: 'Amounts', SplitMethod.shares: 'Shares', SplitMethod.percent: '%'};

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.borderSubtle, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        for (final m in SplitMethod.values)
          Expanded(
            child: Semantics(
              selected: m == method,
              child: Pressable(
                onTap: () => onChanged(m),
                semanticLabel: 'Split by ${_labels[m]}',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: m == method ? c.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: m == method ? const [BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1))] : null,
                  ),
                  child: Text(_labels[m]!, style: TextStyle(fontWeight: m == method ? FontWeight.w600 : FontWeight.w500, color: m == method ? c.text : c.textSecondary, fontSize: 13.5)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.name, required this.avatar, required this.method, required this.controller, required this.resolved});
  final String name;
  final Widget avatar;
  final SplitMethod method;
  final TextEditingController controller;
  final Paise? resolved;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final (prefix, suffix, hint) = switch (method) {
      SplitMethod.amounts => ('₹ ', '', '0'),
      SplitMethod.percent => ('', ' %', '0'),
      SplitMethod.shares => ('', ' ×', '1'),
      SplitMethod.equal => ('', '', ''),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        avatar,
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: t.bodyLarge),
            if (method != SplitMethod.amounts && resolved != null) Text(formatInr(resolved!), style: t.bodySmall),
          ]),
        ),
        SizedBox(
          width: 104,
          child: TextField(
            controller: controller,
            textAlign: TextAlign.right,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            style: t.bodyLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            decoration: InputDecoration(
              prefixText: prefix,
              suffixText: suffix,
              hintText: hint,
              isDense: true,
              filled: true,
              fillColor: c.surfaceMuted,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
        ),
      ]),
    );
  }
}
