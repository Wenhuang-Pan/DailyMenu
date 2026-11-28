/// 日期工具：统一周起点与日期键格式。
library;

/// 稳定的日期键，用于计划表索引与持久化。
String dateKey(DateTime date) {
  final String y = date.year.toString().padLeft(4, '0');
  final String m = date.month.toString().padLeft(2, '0');
  final String d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// 取所在周的周一（本地时间，零点）。
DateTime startOfWeek(DateTime date) {
  final DateTime day = DateTime(date.year, date.month, date.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

const List<String> _weekdayLabels = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

/// 周几标签，如「周五」。
String weekdayLabel(DateTime date) => _weekdayLabels[date.weekday - 1];

/// 月日标签，如「11月21日」。
String monthDayLabel(DateTime date) => '${date.month}月${date.day}日';

/// 是否同一天。
bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
