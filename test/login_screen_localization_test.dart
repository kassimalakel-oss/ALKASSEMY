import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/screens/auth/login_screen.dart';

void main() {
  test('login screen widget can be constructed', () {
    const screen = LoginScreen();
    expect(screen, isA<LoginScreen>());
  });
}
