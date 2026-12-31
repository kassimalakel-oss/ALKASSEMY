import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/product_uom_model.dart';
import 'package:alqasemysoft/screens/products/product_uom_selection_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('invoice unit picker returns the chosen packaging unit', (tester) async {
    await EasyLocalization.ensureInitialized();
    final units = [
      ProductUomModel(
        id: 'piece-1',
        companyId: 'company-1',
        productId: 'product-1',
        name: 'Piece',
        factorToBase: 1,
        isBase: true,
        sellingPrice: 2,
        purchasePrice: 1,
      ),
      ProductUomModel(
        id: 'strip-10',
        companyId: 'company-1',
        productId: 'product-1',
        name: 'Strip',
        kind: 'packaging',
        factorToBase: 10,
        sellingPrice: 18,
        purchasePrice: 14,
      ),
      ProductUomModel(
        id: 'box-12',
        companyId: 'company-1',
        productId: 'product-1',
        name: 'Box',
        kind: 'packaging',
        factorToBase: 12,
        sellingPrice: 20,
        purchasePrice: 16,
      ),
    ];
    ProductUomModel? selected;
    final localization = EasyLocalization(
      supportedLocales: const [Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      child: Builder(
        builder: (context) => MaterialApp(
          home: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  selected = await Navigator.of(context).push<ProductUomModel>(
                    MaterialPageRoute(
                      builder: (_) => ProductUomSelectionScreen(
                        productName: 'Sample product',
                        baseUnitName: 'Piece',
                        units: units,
                        transactionType: ProductUomTransactionType.sale,
                        currencySymbol: 'USD',
                        convertPrice: (price) => price,
                      ),
                    ),
                  );
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(localization);
    await tester.tap(find.text('Open picker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Sample product'), findsOneWidget);
    expect(find.text('Piece'), findsOneWidget);
    expect(find.text('Strip'), findsOneWidget);
    expect(find.text('Box'), findsOneWidget);

    await tester.tap(find.text('Box'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(selected?.id, 'box-12');
    expect(selected?.factorToBase, 12);
    expect(selected?.sellingPrice, 20);
  });

  testWidgets('purchase picker uses purchase prices for packaging choices', (tester) async {
    await EasyLocalization.ensureInitialized();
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
  });
}
