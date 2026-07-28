class ToolbarMetrics {
  static const int itemCount = 9;
  static const double width = 34;
  static const double canvasWidth = 660;
  static const double canvasHeight = 760;
  static const double sideGap = 5;
  static const double topOffset = 100;
  static const double radius = 10;
  static const double buttonSize = 24;
  static const double buttonRadius = 6;
  static const double iconPadding = 5;
  static const double iconSize = 14;
  static const double itemGap = 7;
  static const double verticalPadding = 5;
  static const double tooltipGap = 8;
  static const double tooltipHeight = 24;
  static const double tooltipMaxWidth = 104;
  static const double toastGap = 14;
  static const double statusDotSize = 7;
  static const double statusDotGap = 5;
  static const double statusTopInset = statusDotSize + statusDotGap;
  static const double statusTooltipGap = 7;
  static const double statusTooltipHeight = 26;
  static const double statusTooltipMaxWidth = 146;
  static const double logPanelLeft = width + 2;
  static const double logPanelTop = 12;
  static const double logPanelWidth = 590;
  static const double logPanelHeight = 700;
  static const double logPanelMinHeight = 220;
  static const double logPanelMaxHeight = canvasHeight - logPanelTop - 8;
  static const double logPanelResizeHandleHeight = 22;

  static double heightForItemCount(int itemCount) {
    if (itemCount <= 0) {
      return verticalPadding * 2 + statusTopInset;
    }

    return (buttonSize * itemCount) +
        (itemGap * (itemCount - 1)) +
        (verticalPadding * 2) +
        2 +
        statusTopInset;
  }
}
