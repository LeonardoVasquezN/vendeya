import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendeya/core/utils/validadores.dart';

void main() {
  test('Validadores de login', () {
    expect(Validadores.email(''), isNotNull);
    expect(Validadores.email('x@y'), isNotNull);
    expect(Validadores.email('a@b.com'), isNull);
    expect(Validadores.contrasena('123'), isNotNull);
    expect(Validadores.contrasena('123456'), isNull);
  });

  testWidgets('smoke', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Text('ok')));
    expect(find.text('ok'), findsOneWidget);
  });
}
