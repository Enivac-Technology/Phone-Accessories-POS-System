import 'package:intl/intl.dart';

class Formatters {
  static final NumberFormat _lkrFormat = NumberFormat.currency(
    locale: 'en_LK',
    symbol: 'Rs. ',
    decimalDigits: 2,
  );

  static final DateFormat _dateTimeFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _timeFormat = DateFormat('hh:mm a');

  static String currency(num amount) => _lkrFormat.format(amount);

  static String dateTime(DateTime dt) => _dateTimeFormat.format(dt);

  static String date(DateTime dt) => _dateFormat.format(dt);

  static String time(DateTime dt) => _timeFormat.format(dt);
}
