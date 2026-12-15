import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pagewick/features/reader/reader_viewer.dart';

void main() {
  // pdfrx's own menu: Copy and Select all, Copy shown from the wrong
  // permission bit (docs/gotchas.md).
  List<ContextMenuButtonItem> pdfrxMenu({required bool withCopy}) => [
    if (withCopy)
      ContextMenuButtonItem(onPressed: () {}, type: ContextMenuButtonType.copy),
    ContextMenuButtonItem(
      onPressed: () {},
      type: ContextMenuButtonType.selectAll,
    ),
  ];

  List<ContextMenuButtonType> types(List<ContextMenuButtonItem> items) => [
    for (final item in items) item.type,
  ];

  test('a PDF that forbids copying loses the Copy pdfrx offered', () {
    final items = pdfrxMenu(withCopy: true);
    fixCopyItem(items, allowed: false, onCopy: () {});
    expect(types(items), [ContextMenuButtonType.selectAll]);
  });

  test('a PDF that allows copying gets the Copy pdfrx left out', () {
    var copied = false;
    final items = pdfrxMenu(withCopy: false);
    fixCopyItem(items, allowed: true, onCopy: () => copied = true);
    expect(types(items), [
      ContextMenuButtonType.copy,
      ContextMenuButtonType.selectAll,
    ]);
    items.first.onPressed!();
    expect(copied, isTrue, reason: 'our Copy, not pdfrx\'s');
  });

  test('never two Copy items', () {
    final items = pdfrxMenu(withCopy: true);
    fixCopyItem(items, allowed: true, onCopy: () {});
    expect(
      types(items).where((t) => t == ContextMenuButtonType.copy),
      hasLength(1),
    );
  });
}
