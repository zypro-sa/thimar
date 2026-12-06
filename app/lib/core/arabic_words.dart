/// كتابة المبالغ بالحروف العربية (للاتفاقيات): 100000 → «مائة ألف ريال سعودي»
const _ones = [
  '', 'واحد', 'اثنان', 'ثلاثة', 'أربعة', 'خمسة', 'ستة', 'سبعة', 'ثمانية', 'تسعة', 'عشرة',
  'أحد عشر', 'اثنا عشر', 'ثلاثة عشر', 'أربعة عشر', 'خمسة عشر', 'ستة عشر', 'سبعة عشر', 'ثمانية عشر', 'تسعة عشر',
];
const _tens = ['', '', 'عشرون', 'ثلاثون', 'أربعون', 'خمسون', 'ستون', 'سبعون', 'ثمانون', 'تسعون'];
const _hundreds = ['', 'مائة', 'مائتان', 'ثلاثمائة', 'أربعمائة', 'خمسمائة', 'ستمائة', 'سبعمائة', 'ثمانمائة', 'تسعمائة'];

String _below1000(int n) {
  final parts = <String>[];
  if (n >= 100) parts.add(_hundreds[n ~/ 100]);
  final r = n % 100;
  if (r > 0) {
    if (r < 20) {
      parts.add(_ones[r]);
    } else {
      final u = r % 10;
      parts.add(u == 0 ? _tens[r ~/ 10] : '${_ones[u]} و${_tens[r ~/ 10]}');
    }
  }
  return parts.join(' و');
}

/// [forms]: المفرد، المثنى، الجمع (3-10)، التمييز (11-99)
String _scaled(int g, List<String> forms) {
  final rem = g % 100;
  final hundredsPart = g - rem;
  final prefix = hundredsPart > 0 ? _below1000(hundredsPart) : '';
  String tail;
  if (rem == 0) {
    tail = forms[0];
    return '$prefix $tail'.trim();
  } else if (rem == 1) {
    tail = forms[0];
  } else if (rem == 2) {
    tail = forms[1];
  } else if (rem <= 10) {
    tail = '${_below1000(rem)} ${forms[2]}';
  } else {
    tail = '${_below1000(rem)} ${forms[3]}';
  }
  return prefix.isEmpty ? tail : '$prefix و$tail';
}

String integerToArabicWords(int n) {
  if (n == 0) return 'صفر';
  final groups = <String>[];
  final billions = n ~/ 1000000000;
  final millions = (n ~/ 1000000) % 1000;
  final thousands = (n ~/ 1000) % 1000;
  final rest = n % 1000;
  if (billions > 0) groups.add(_scaled(billions, const ['مليار', 'ملياران', 'مليارات', 'ملياراً']));
  if (millions > 0) groups.add(_scaled(millions, const ['مليون', 'مليونان', 'ملايين', 'مليوناً']));
  if (thousands > 0) groups.add(_scaled(thousands, const ['ألف', 'ألفان', 'آلاف', 'ألفاً']));
  if (rest > 0) groups.add(_below1000(rest));
  return groups.join(' و');
}

/// المبلغ بالريال والهللة
String amountToArabicWords(double amount) {
  final riyals = amount.floor();
  final halalas = ((amount - riyals) * 100).round();
  final r = '${integerToArabicWords(riyals)} ريال سعودي';
  return halalas > 0 ? '$r و${integerToArabicWords(halalas)} هللة' : r;
}
