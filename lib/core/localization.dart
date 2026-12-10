import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Iraqi month names, used wherever Material widgets (the date picker) name a month.
const iraqiMonths = [
  'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران',
  'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول',
];

DateFormat _latin(DateFormat f) => f..useNativeDigits = false;

/// Arabic Material texts with Latin digits (123) and Iraqi month names.
class IraqiMaterialLocalizations extends MaterialLocalizationAr {
  IraqiMaterialLocalizations()
      : super(
          fullYearFormat: _latin(DateFormat.y('ar')),
          compactDateFormat: DateFormat('dd/MM/yyyy', 'en'),
          shortDateFormat: DateFormat('dd/MM/yyyy', 'en'),
          mediumDateFormat: _latin(DateFormat.MMMEd('ar')),
          longDateFormat: _latin(DateFormat.yMMMMEEEEd('ar')),
          yearMonthFormat: _latin(DateFormat.yMMMM('ar')),
          shortMonthDayFormat: _latin(DateFormat.MMMd('ar')),
          decimalFormat: NumberFormat.decimalPattern('en'),
          twoDigitZeroPaddedFormat: NumberFormat('00', 'en'),
        );

  static final _weekday = _latin(DateFormat.EEEE('ar'));
  String _month(DateTime d) => iraqiMonths[d.month - 1];

  @override
  String formatYear(DateTime date) => '${date.year}';

  @override
  String formatMonthYear(DateTime date) => '${_month(date)} ${date.year}';

  @override
  String formatShortMonthDay(DateTime date) => '${date.day} ${_month(date)}';

  @override
  String formatMediumDate(DateTime date) => '${_weekday.format(date)}، ${date.day} ${_month(date)}';

  @override
  String formatFullDate(DateTime date) =>
      '${_weekday.format(date)}، ${date.day} ${_month(date)} ${date.year}';

  static const LocalizationsDelegate<MaterialLocalizations> delegate = _Delegate();
}

class _Delegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _Delegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(IraqiMaterialLocalizations());

  @override
  bool shouldReload(_Delegate old) => false;
}
