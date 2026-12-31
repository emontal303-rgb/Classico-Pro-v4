import 'package:classico_pro/core/accounting/money.dart';
import 'package:flutter/services.dart';

/// Live [TextInputFormatter] for monetary inputs:
/// - Converts Arabic-Indic digits (`٠..٩`) and `٫` to ASCII digits and `.`
/// - Strips invalid characters
/// - Inserts thousands commas automatically (`1234.56` -> `1,234.56`)
/// - Limits fractional digits strictly to 2 decimal places (`.34`)
class MoneyTextInputFormatter extends TextInputFormatter {
  const MoneyTextInputFormatter({this.allowNegative = false});

  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String raw = Money.normalizeArabicDigits(newValue.text);
    if (raw.isEmpty) return newValue.copyWith(text: '');

    final StringBuffer cleaned = StringBuffer();
    bool hasDot = false;
    bool isNegative = false;
    int fracDigits = 0;

    for (int i = 0; i < raw.length; i++) {
      final String ch = raw[i];
      if (ch == '-' && allowNegative && i == 0) {
        isNegative = true;
      } else if (ch == '.' && !hasDot) {
        hasDot = true;
        cleaned.write('.');
      } else if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        if (hasDot) {
          if (fracDigits >= 2) continue;
          fracDigits++;
        }
        cleaned.write(ch);
      }
    }

    final String value = cleaned.toString();
    if (value == '.' && allowNegative && isNegative) {
      return const TextEditingValue(
        text: '-0.',
        selection: TextSelection.collapsed(offset: 3),
      );
    }
    if (value == '.') {
      return const TextEditingValue(
        text: '0.',
        selection: TextSelection.collapsed(offset: 2),
      );
    }

    final int dotIdx = value.indexOf('.');
    String intPart = dotIdx >= 0 ? value.substring(0, dotIdx) : value;
    final String fracPart = dotIdx >= 0 ? value.substring(dotIdx) : '';

    // Remove leading zeros while keeping a single zero before decimals/empty.
    intPart = intPart.replaceFirst(RegExp(r'^0+(?=\d)'), '');

    final String grouped = _group(intPart);
    final String formatted = '${isNegative ? '-' : ''}$grouped$fracPart';

    // Keep cursor anchored naturally at end when typing/formatting commas.
    final int offset = formatted.length;
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  static String _group(String digits) {
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final int rem = digits.length - i;
      if (i > 0 && rem % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }
}
