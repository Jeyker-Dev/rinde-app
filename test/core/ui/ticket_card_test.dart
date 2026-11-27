import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/ticket_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('TicketCard shows its child on the card surface', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AhorraTheme.light(),
        home: const Scaffold(body: TicketCard(child: Text('Total'))),
      ),
    );

    expect(find.text('Total'), findsOneWidget);
    final material = tester.widget<Material>(
      find.descendant(of: find.byType(TicketCard), matching: find.byType(Material)),
    );
    expect(material.color, const Color(0xFFFFFFFF));
  });

  test('ticket edge cuts teeth along the bottom and keeps the top straight', () {
    const size = Size(120, 80);
    final path = TicketEdgeClipper().getClip(size);

    // Top edge is part of the card.
    expect(path.contains(const Offset(60, 1)), isTrue);
    // Tooth tips reach the bottom; the gaps between them are cut out.
    final tooth = TicketEdgeClipper.toothWidth;
    final depth = TicketEdgeClipper.toothDepth;
    expect(path.contains(Offset(tooth / 2, size.height - 1)), isTrue);
    expect(path.contains(Offset(tooth, size.height - 1)), isFalse);
    expect(path.contains(Offset(tooth, size.height - depth - 1)), isTrue);
  });
}
