// lib/services/pdf/warehouse_report_exporter.dart
import 'package:material_ui/material_ui.dart';
import 'dart:typed_data';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../utils/theme_helper.dart';
import 'warehouse_report_pdf_generator.dart';
import 'package:pdf/pdf.dart';

class WarehouseReportExporter {
  static final WarehouseReportPdfGenerator _generator =
      WarehouseReportPdfGenerator();

  /// عرض قائمة خيارات الطباعة/المشاركة/المعاينة
  static Future<void> showExportOptions({
    required BuildContext context,
    required Uint8List pdfBytes,
    required String filename,
    String? userId,
    String? companyId,
  }) async {
    _generator.initContext(userId: userId, companyId: companyId);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[600] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'report_options'.tr(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 20),

              // ✅ خيار الطباعة
              _buildOptionTile(
                context: ctx,
                icon: Icons.print,
                iconColor: primaryColor,
                title: 'print'.tr(),
                subtitle: 'open_print_window'.tr(),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Printing.layoutPdf(
                    onLayout: (format) async => pdfBytes,
                    name: filename,
                  );
                },
                isDark: isDark,
              ),

              // ✅ خيار المعاينة
              _buildOptionTile(
                context: ctx,
                icon: Icons.preview,
                iconColor: Colors.blue,
                title: 'preview'.tr(),
                subtitle: 'preview_before_print'.tr(),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _PdfPreviewScreen(
                        pdfBytes: pdfBytes,
                        filename: filename,
                      ),
                    ),
                  );
                },
                isDark: isDark,
              ),

              // ✅ خيار المشاركة
              _buildOptionTile(
                context: ctx,
                icon: Icons.share,
                iconColor: Colors.green,
                title: 'share'.tr(),
                subtitle: 'share_report_as_pdf'.tr(),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Printing.sharePdf(bytes: pdfBytes, filename: filename);
                },
                isDark: isDark,
              ),

              // ✅ خيار الحفظ
              _buildOptionTile(
                context: ctx,
                icon: Icons.save_alt,
                iconColor: Colors.orange,
                title: 'save_pdf'.tr(),
                subtitle: 'save_report_to_device'.tr(),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Printing.sharePdf(bytes: pdfBytes, filename: filename);
                },
                isDark: isDark,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconColor),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white : Colors.black87,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 12,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
      ),
      trailing: Icon(
        Icons.arrow_forward_ios,
        size: 16,
        color: isDark ? Colors.grey[400] : Colors.grey[400],
      ),
      onTap: onTap,
    );
  }

  /// تصدير تقرير جرد المخازن - ✅ إضافة currencyCode
  static Future<void> exportInventoryReport({
    required BuildContext context,
    required List<Map<String, dynamic>> warehouseData,
    required Map<String, dynamic> summary,
    String? warehouseName,
    String? userId,
    String? companyId,
    String? currencyCode, // ✅ إضافة المعامل
  }) async {
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    _generator.initContext(userId: userId, companyId: companyId);

    final pdfBytes = await _generator.generateWarehouseInventoryReport(
      warehouseData: warehouseData,
      summary: summary,
      settingsProvider: sp,
      warehouseName: warehouseName,
      currencyCode: currencyCode, // ✅ تمرير العملة إلى المولد
    );

    if (!context.mounted) return;

    await showExportOptions(
      context: context,
      pdfBytes: pdfBytes,
      filename:
          'inventory_report_${DateTime.now().toString().substring(0, 10)}.pdf',
      userId: userId,
      companyId: companyId,
    );
  }

  /// تصدير بطاقة مخزون
  static Future<void> exportStockCard({
    required BuildContext context,
    required Map<String, dynamic> stockCard,
    String? userId,
    String? companyId,
    String? currencyCode, // ✅ إضافة المعامل
  }) async {
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    _generator.initContext(userId: userId, companyId: companyId);

    final product = stockCard['product'] as Map<String, dynamic>?;
    final pdfBytes = await _generator.generateWarehouseStockCard(
      stockCard: stockCard,
      settingsProvider: sp,
      currencyCode: currencyCode, // ✅ تمرير العملة إلى المولد
    );

    if (!context.mounted) return;

    await showExportOptions(
      context: context,
      pdfBytes: pdfBytes,
      filename: 'stock_card_${product?['code'] ?? 'product'}.pdf',
      userId: userId,
      companyId: companyId,
    );
  }

  /// تصدير تقرير تقييم المخازن
  static Future<void> exportValuationReport({
    required BuildContext context,
    required Map<String, dynamic> valuation,
    String? warehouseName,
    String? userId,
    String? companyId,
    String? currencyCode, // ✅ إضافة المعامل
  }) async {
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    _generator.initContext(userId: userId, companyId: companyId);

    final pdfBytes = await _generator.generateWarehouseValuationReport(
      valuation: valuation,
      settingsProvider: sp,
      warehouseName: warehouseName,
      currencyCode: currencyCode, // ✅ تمرير العملة إلى المولد
    );

    if (!context.mounted) return;

    await showExportOptions(
      context: context,
      pdfBytes: pdfBytes,
      filename:
          'valuation_report_${DateTime.now().toString().substring(0, 10)}.pdf',
      userId: userId,
      companyId: companyId,
    );
  }
}

// ============================================================
// 📄 شاشة معاينة PDF
// ============================================================
class _PdfPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String filename;

  const _PdfPreviewScreen({
    required this.pdfBytes,
    required this.filename,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: isDark ? ThemeHelper.darkBackground : Colors.white,
      appBar: AppBar(
        title: Text(
          filename.replaceAll('.pdf', ''),
          style: const TextStyle(fontSize: 16),
        ),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'print'.tr(),
            onPressed: () async => await Printing.layoutPdf(
              onLayout: (format) async => pdfBytes,
              name: filename,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'share'.tr(),
            onPressed: () async => await Printing.sharePdf(
              bytes: pdfBytes,
              filename: filename,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.save_alt),
            tooltip: 'save_pdf'.tr(),
            onPressed: () async => await Printing.sharePdf(
              bytes: pdfBytes,
              filename: filename,
            ),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => pdfBytes,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        initialPageFormat: PdfPageFormat.a4,
        pdfPreviewPageDecoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.grey[200],
        ),
      ),
    );
  }
}
