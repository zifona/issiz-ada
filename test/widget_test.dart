import 'package:flutter_test/flutter_test.dart';
import 'package:issiz_ada/main.dart';

void main() {
  test('Gerçek reklam kimliği verilmezse test reklamı kullanılır', () {
    expect(odulluReklamId, testOdulluReklamId);
    expect(oyunDosyasi, 'assets/oyun/index.html');
  });
}
