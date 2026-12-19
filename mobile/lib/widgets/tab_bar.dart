import 'package:flutter/material.dart';

import '../theme.dart';

// One tab in the bar: its icons (off and on), name, and a red count.
class TabItem {
  const TabItem(this.icon, this.iconOn, this.label, {this.badge = 0});
  final IconData icon, iconOn;
  final String label;
  final int badge;
}

// The floating white pill at the bottom, staff and parents alike.
class PillTabBar extends StatelessWidget {
  const PillTabBar({super.key, required this.items, required this.index, required this.onTap});
  final List<TabItem> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        height: 62,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: C.border),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 20, offset: Offset(0, 6))],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: Semantics(
                  selected: index == i,
                  button: true,
                  label: items[i].badge > 0 ? '${items[i].label}, ${items[i].badge} new' : items[i].label,
                  child: InkResponse(
                    onTap: () => onTap(i),
                    radius: 32,
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 52,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: index == i ? C.brandSoft : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                        child: Badge(
                          isLabelVisible: items[i].badge > 0,
                          label: Text(items[i].badge > 99 ? '99+' : '${items[i].badge}'),
                          backgroundColor: C.danger,
                          child: Icon(index == i ? items[i].iconOn : items[i].icon, color: index == i ? C.brand : C.text2, size: 25),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
