import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alqasemysoft/services/local_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('stores base currency snapshots separately for each company', () async {
    await LocalStorageService.saveCompanyBaseCurrency(
      companyId: 'company-a',
      code: 'USD',
      symbol: r'$',
      name: 'US Dollar',
      nameAr: 'دولار أمريكي',
    );
    await LocalStorageService.saveCompanyBaseCurrency(
      companyId: 'company-b',
      code: 'YER',
      symbol: '﷼',
      name: 'Yemeni Rial',
      nameAr: 'ريال يمني',
    );

    final usd = await LocalStorageService.getCompanyBaseCurrency('company-a');
    final yer = await LocalStorageService.getCompanyBaseCurrency('company-b');
    final missing = await LocalStorageService.getCompanyBaseCurrency('company-c');

    expect(usd?['code'], 'USD');
    expect(usd?['symbol'], r'$');
    expect(yer?['code'], 'YER');
    expect(missing, isNull);
  });
}
