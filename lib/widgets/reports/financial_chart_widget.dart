// lib/widgets/reports/financial_chart_widget.dart
import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';

import 'package:easy_localization/easy_localization.dart';
enum FinancialChartType { bar, line, pie }

class FinancialChartWidget extends StatefulWidget {
  final String title;
  final FinancialChartType chartType;
  final Map<String, double> data;
  final List<FlSpot>? lineData;

  const FinancialChartWidget({
    super.key,
    required this.title,
    required this.chartType,
    required this.data,
    this.lineData,
  });

  @override
  State<FinancialChartWidget> createState() => _FinancialChartWidgetState();
}

class _FinancialChartWidgetState extends State<FinancialChartWidget> {
  int touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                // يمكن إضافة أيقونة أو زر هنا
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: _buildChart(),
            ),
            const SizedBox(height: 8),
            // وسيلة الإيضاح (Legend)
            if (widget.chartType == FinancialChartType.bar ||
                widget.chartType == FinancialChartType.pie)
              _buildLegend(),
          ],
        ),
      ),
    );
  }

  Widget _buildChart() {
    switch (widget.chartType) {
      case FinancialChartType.bar:
        return _buildBarChart();
      case FinancialChartType.line:
        return _buildLineChart();
      case FinancialChartType.pie:
        return _buildPieChart();
    }
  }

  Widget _buildBarChart() {
    final items = widget.data.entries.toList();
    if (items.isEmpty) {
      return Center(child: Text('_pdf_dynamic_label_0303'.tr()));
    }

    final maxValue = items.map((e) => e.value).reduce((a, b) => a > b ? a : b);

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxValue * 1.2,
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (group) => Colors.grey[800]!,
            tooltipPadding: const EdgeInsets.all(8),
            tooltipMargin: 8,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final item = items[group.x];
              return BarTooltipItem(
                '${item.key}\n',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                children: [
                  TextSpan(
                    text: '${item.value.toStringAsFixed(2)} ر.ي',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index >= 0 && index < items.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      items[index].key,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                }
                return const Text('');
              },
              reservedSize: 40,
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              getTitlesWidget: (value, meta) {
                return Text(
                  value.toInt().toString(),
                  style: const TextStyle(fontSize: 11),
                );
              },
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxValue / 5,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: Colors.grey[300]!,
              strokeWidth: 1,
            );
          },
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.grey[300]!, width: 1),
        ),
        barGroups: items.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          return BarChartGroupData(
            x: index,
            barRods: [
              BarChartRodData(
                toY: item.value,
                color: _getColorForIndex(index),
                width: 35,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(6),
                ),
                backDrawRodData: BackgroundBarChartRodData(
                  show: true,
                  toY: maxValue,
                  color: Colors.grey[200],
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildLineChart() {
    if (widget.lineData == null || widget.lineData!.isEmpty) {
      return Center(child: Text('_pdf_dynamic_label_0303'.tr()));
    }

    final maxY =
        widget.lineData!.map((spot) => spot.y).reduce((a, b) => a > b ? a : b);

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: true,
          horizontalInterval: maxY / 5,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: Colors.grey[300]!,
              strokeWidth: 1,
            );
          },
          getDrawingVerticalLine: (value) {
            return FlLine(
              color: Colors.grey[300]!,
              strokeWidth: 0.5,
            );
          },
        ),
        titlesData: FlTitlesData(
          show: true,
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: 1,
              getTitlesWidget: (value, meta) {
                // يمكن تخصيص العناوين حسب الحاجة
                return Text(
                  value.toInt().toString(),
                  style: const TextStyle(fontSize: 11),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              getTitlesWidget: (value, meta) {
                return Text(
                  value.toInt().toString(),
                  style: const TextStyle(fontSize: 11),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.grey[300]!, width: 1),
        ),
        minX: 0,
        maxX: widget.lineData!.length.toDouble() - 1,
        minY: 0,
        maxY: maxY * 1.2,
        lineBarsData: [
          LineChartBarData(
            spots: widget.lineData!,
            isCurved: true,
            color: Colors.blue,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 5,
                  color: Colors.blue,
                  strokeWidth: 2,
                  strokeColor: Colors.white,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              color: Colors.blue.withValues(alpha: 0.15),
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (touchedSpot) => Colors.grey[800]!,
            tooltipPadding: const EdgeInsets.all(8),
            tooltipMargin: 8,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                return LineTooltipItem(
                  '${spot.y.toStringAsFixed(2)} ر.ي\n',
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                );
              }).toList();
            },
          ),
          handleBuiltInTouches: true,
        ),
      ),
    );
  }

  Widget _buildPieChart() {
    final items = widget.data.entries.toList();
    if (items.isEmpty) {
      return Center(child: Text('_pdf_dynamic_label_0303'.tr()));
    }

    final total = items.map((e) => e.value).reduce((a, b) => a + b);

    return PieChart(
      PieChartData(
        pieTouchData: PieTouchData(
          enabled: true,
          touchCallback: (FlTouchEvent event, pieTouchResponse) {
            setState(() {
              if (!event.isInterestedForInteractions ||
                  pieTouchResponse == null ||
                  pieTouchResponse.touchedSection == null) {
                touchedIndex = -1;
                return;
              }
              touchedIndex =
                  pieTouchResponse.touchedSection!.touchedSectionIndex;
            });
          },
        ),
        sections: items.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          final percentage = total > 0 ? (item.value / total) * 100 : 0;
          final isTouched = index == touchedIndex;

          return PieChartSectionData(
            value: item.value,
            title: percentage >= 5 ? '${percentage.toStringAsFixed(1)}%' : '',
            color: _getColorForIndex(index),
            radius: isTouched ? 90 : 75,
            titleStyle: TextStyle(
              fontSize: isTouched ? 14 : 12,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            badgeWidget: isTouched
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: Text(
                      '${item.value.toStringAsFixed(0)} ر.ي',
                      style: TextStyle(
                        fontSize: 11,
                        color: _getColorForIndex(index),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                : null,
            badgePositionPercentageOffset: 85,
          );
        }).toList(),
        sectionsSpace: 2,
        centerSpaceRadius: 45,
        startDegreeOffset: -90,
      ),
    );
  }

  Widget _buildLegend() {
    final items = widget.data.entries.toList();

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: items.asMap().entries.map((entry) {
        final index = entry.key;
        final item = entry.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: _getColorForIndex(index),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              item.key,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        );
      }).toList(),
    );
  }

  Color _getColorForIndex(int index) {
    const colors = [
      Color(0xFF1A237E), // أزرق داكن
      Color(0xFFE53935), // أحمر
      Color(0xFF43A047), // أخضر
      Color(0xFFFB8C00), // برتقالي
      Color(0xFF8E24AA), // بنفسجي
      Color(0xFF00ACC1), // فيروزي
      Color(0xFFFFB300), // ذهبي
      Color(0xFF5D4037), // بني
    ];
    return colors[index % colors.length];
  }
}
