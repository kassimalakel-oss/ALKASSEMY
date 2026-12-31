import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alqasemysoft/models/product_uom_model.dart';
import 'package:alqasemysoft/screens/products/product_uom_selection_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Mock the platform store used by easy_localization in widget tests.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  testWidgets('purchase picker uses purchase prices for packaging choices', (
    tester,
  ) async {
    final box = ProductUomModel(
      id: 'box-12',
      companyId: 'company-1',
      productId: 'product-1',
      name: 'Box',
      kind: 'packaging',
      factorToBase: 12,
      sellingPrice: 20,
      purchasePrice: 16,
    );
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        startLocale: const Locale('en'),
        child: MaterialApp(
          home: ProductUomSelectionScreen(
            productName: 'Sample product',
            baseUnitName: 'Piece',
            units: [box],
            transactionType: ProductUomTransactionType.purchase,
            currencySymbol: 'USD',
            convertPrice: (price) => price,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('16.00'), findsOneWidget);
    expect(find.textContaining('20.00'), findsNothing);
  }, tags: ['product-uom-picker']);
}
