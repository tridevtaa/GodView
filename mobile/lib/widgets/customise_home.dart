import 'package:flutter/material.dart';

import '../data/home_layout.dart';
import '../theme.dart';
import 'fact_card.dart' show CardName, SmallCard;

// One of Home's cards: its key (the website's too, where it has the same
// card), its name in Customise Home, and the card.
typedef HomeEntry = ({String key, String label, Widget card});

// Too much in these for half the width.
const _wide = {'rings', 'progress', 'attendance', 'coming', 'upcoming', 'notices', 'contact'};

// Home's cards the way this person arranged them, then the button to change
// that.
mixin CustomisableHome<T extends StatefulWidget> on State<T> {
  HomeLayout layout = const HomeLayout();
  String get layoutScope;
  String get layoutAccount;
  int _version = 0;

  Future<void> loadLayout() async {
    final version = ++_version;
    final scope = layoutScope, account = layoutAccount;
    final local = await readLocalLayout(scope, account);
    if (local != null && mounted && version == _version) setState(() => layout = local);
    final got = await syncHomeLayout(scope, account);
    if (mounted && version == _version) setState(() => layout = got);
  }

  // Every card, on or hidden.
  Future<void> _customise(List<HomeEntry> cards) async {
    final labels = {for (final c in cards) c.key: c.label};
    final next = await showModalBottomSheet<HomeLayout>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CustomiseSheet(layout: layout, keys: [for (final c in cards) c.key], labels: labels),
    );
    if (next == null || !mounted) return;
    _version++;
    setState(() => layout = next);
    final saved = await saveHomeLayout(layoutScope, layoutAccount, next);
    if (!saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved on this phone. It will sync when you’re back online.')));
    }
  }

  List<Widget> homeCards(List<HomeEntry> cards) {
    final byKey = {for (final c in cards) c.key: c};
    final keys = layout.visible([for (final c in cards) c.key]);
    bool small(int i) => i < keys.length && layout.small(keys[i]) && !_wide.contains(keys[i]);
    Widget card(int i) => KeyedSubtree(key: ValueKey('card-${keys[i]}'), child: CardName(keys[i], byKey[keys[i]]!.label, child: byKey[keys[i]]!.card));
    final shown = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      // Two small cards share a line; one on its own gets all of it
      if (small(i) && small(i + 1)) {
        shown.add(
          IntrinsicHeight(
            key: ValueKey('pair-${keys[i]}'),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: SmallCard(child: card(i))),
              const SizedBox(width: 12),
              Expanded(child: SmallCard(child: card(i + 1))),
            ]),
          ),
        );
        i++;
      } else {
        shown.add(card(i));
      }
    }
    return [
      ...shown,
      Padding(
        key: const ValueKey('customise'),
        padding: const EdgeInsets.only(top: 12),
        child: Center(
          child: TextButton.icon(
            onPressed: () => _customise(cards),
            style: TextButton.styleFrom(foregroundColor: C.text3),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('Customise Home'),
          ),
        ),
      ),
    ];
  }
}

class CustomiseSheet extends StatefulWidget {
  const CustomiseSheet({super.key, required this.layout, required this.keys, required this.labels});
  final HomeLayout layout;
  final List<String> keys; // every card, in the recommended order
  final Map<String, String> labels; // the ones to list

  @override
  State<CustomiseSheet> createState() => _CustomiseSheetState();
}

class _CustomiseSheetState extends State<CustomiseSheet> {
  late final listed = widget.labels.keys.toSet();
  late List<String> order = widget.layout.all(widget.keys).where(listed.contains).toList();
  late Set<String> hidden = widget.layout.hidden.where(listed.contains).toSet();
  late Set<String> pinned = widget.layout.pinned.where(listed.contains).toSet();
  final sizes = <String, String>{}; // what was changed here
  bool reset = false;

  bool _small(String key) => (sizes[key] ?? (reset ? null : widget.layout.sizes[key])) == 'small';

  void _done() => Navigator.pop(context, reset ? HomeLayout.reset() : widget.layout.change(widget.keys, order: order, hidden: hidden, pinned: pinned, sizes: sizes));

  @override
  Widget build(BuildContext context) {
    final order = pinFirst(this.order, pinned);
    return ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(
            children: [
              const Expanded(child: Text('Customise Home', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
              if (!reset && (widget.layout.custom || hidden.isNotEmpty))
                TextButton(
                  onPressed: () => setState(() {
                    reset = true;
                    this.order = widget.keys.where(listed.contains).toList();
                    hidden = {};
                    pinned = {};
                    sizes.clear();
                  }),
                  child: const Text('Reset'),
                ),
            ],
          ),
        ),
        Flexible(
          child: ReorderableListView.builder(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            itemCount: order.length,
            onReorderItem: (from, to) => setState(() {
              reset = false;
              this.order = [...order]..insert(to, order[from])..removeAt(from < to ? from : from + 1);
            }),
            itemBuilder: (context, i) {
              final key = order[i];
              return ListTile(
                key: ValueKey(key),
                leading: ReorderableDragStartListener(
                  index: i,
                  child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded, color: C.text3)),
                ),
                title: Text(widget.labels[key]!, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: _wide.contains(key)
                    ? null
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: InkWell(
                          onTap: () => setState(() {
                            sizes[key] = _small(key) ? 'wide' : 'small';
                            reset = false;
                          }),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(_small(key) ? 'Half width' : 'Full width', style: TextStyle(fontSize: 13, color: C.brand)),
                          ),
                        ),
                      ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: pinned.contains(key) ? 'Unpin' : 'Pin to the top',
                    onPressed: () => setState(() {
                      reset = false;
                      pinned.contains(key) ? pinned.remove(key) : pinned.add(key);
                    }),
                    icon: Icon(pinned.contains(key) ? Icons.push_pin_rounded : Icons.push_pin_outlined, size: 20, color: pinned.contains(key) ? C.brand : C.text3),
                  ),
                  Switch(
                  value: !hidden.contains(key),
                  onChanged: (on) => setState(() {
                    reset = false;
                    on ? hidden.remove(key) : hidden.add(key);
                  }),
                ),
                ]),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _done, child: const Text('Done'))),
        ),
      ],
    ),
  );
  }
}
