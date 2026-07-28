import 'package:flutter_test/flutter_test.dart';
import 'package:follow_codex/toolbar_metrics.dart';

void main() {
  test('bar height adapts to item count', () {
    expect(ToolbarMetrics.heightForItemCount(4), 141);
    expect(ToolbarMetrics.heightForItemCount(ToolbarMetrics.itemCount), 296);
  });

  test('bar keeps requested dimensions', () {
    expect(ToolbarMetrics.itemCount, 9);
    expect(ToolbarMetrics.width, 34);
    expect(ToolbarMetrics.canvasWidth, 660);
    expect(ToolbarMetrics.canvasHeight, 760);
    expect(ToolbarMetrics.sideGap, 5);
    expect(ToolbarMetrics.radius, 10);
    expect(ToolbarMetrics.buttonSize, 24);
    expect(ToolbarMetrics.iconPadding, 5);
    expect(ToolbarMetrics.iconSize, 14);
    expect(ToolbarMetrics.itemGap, 7);
    expect(ToolbarMetrics.verticalPadding, 5);
    expect(ToolbarMetrics.tooltipGap, 8);
    expect(ToolbarMetrics.tooltipMaxWidth, 104);
    expect(ToolbarMetrics.toastGap, 14);
    expect(ToolbarMetrics.statusDotSize, 7);
    expect(ToolbarMetrics.statusDotGap, 5);
    expect(ToolbarMetrics.statusTopInset, 12);
    expect(ToolbarMetrics.statusTooltipGap, 7);
    expect(ToolbarMetrics.statusTooltipHeight, 26);
    expect(ToolbarMetrics.statusTooltipMaxWidth, 146);
    expect(ToolbarMetrics.logPanelLeft, 36);
    expect(ToolbarMetrics.logPanelTop, 12);
    expect(ToolbarMetrics.logPanelWidth, 590);
    expect(ToolbarMetrics.logPanelHeight, 700);
    expect(ToolbarMetrics.logPanelMinHeight, 220);
    expect(ToolbarMetrics.logPanelMaxHeight, 740);
    expect(ToolbarMetrics.logPanelResizeHandleHeight, 22);
  });

  test('canvas width fits the full status tooltip', () {
    const statusTooltipRightEdge = ToolbarMetrics.width +
        ToolbarMetrics.statusTooltipGap +
        ToolbarMetrics.statusTooltipMaxWidth;

    expect(ToolbarMetrics.canvasWidth, greaterThan(statusTooltipRightEdge));
  });
}
