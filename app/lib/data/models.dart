import '../core/format.dart';

double _num(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.parse(v.toString()));
DateTime _date(dynamic v) => DateTime.parse(v as String);

class Profile {
  Profile({required this.id, required this.role, this.fullName});
  final String id;
  final String role;
  final String? fullName;
  bool get isOwner => role == 'owner';

  factory Profile.fromMap(Map<String, dynamic> m) =>
      Profile(id: m['id'] as String, role: m['role'] as String, fullName: m['full_name'] as String?);
}

class Investor {
  Investor({
    required this.id,
    required this.fullName,
    this.userId,
    this.phone,
    this.email,
    this.relation,
    this.bankName,
    this.iban,
    this.notes,
  });

  final String id;
  final String fullName;
  final String? userId, phone, email, relation, bankName, iban, notes;

  bool get hasAccount => userId != null;

  factory Investor.fromMap(Map<String, dynamic> m) => Investor(
        id: m['id'] as String,
        fullName: m['full_name'] as String,
        userId: m['user_id'] as String?,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        relation: m['relation'] as String?,
        bankName: m['bank_name'] as String?,
        iban: m['iban'] as String?,
        notes: m['notes'] as String?,
      );
}

/// حالة المساهمة كما تظهر للمستخدم
enum DueState { active, soon, overdue, completed, cancelled }

class Contribution {
  Contribution({
    required this.id,
    required this.investorId,
    required this.investorName,
    required this.amount,
    required this.startDate,
    required this.returnRate,
    required this.durationMonths,
    required this.maturityDate,
    required this.returnAmount,
    required this.totalDue,
    required this.status,
    required this.paid,
    this.notes,
  });

  final String id, investorId, investorName, status;
  final double amount, returnRate, returnAmount, totalDue, paid;
  final int durationMonths;
  final DateTime startDate, maturityDate;
  final String? notes;

  double get remaining => totalDue - paid;
  double get progress => totalDue <= 0 ? 0 : (paid / totalDue).clamp(0, 1).toDouble();

  int daysToMaturity([DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return maturityDate.difference(today).inDays;
  }

  DueState state([DateTime? now]) {
    if (status == 'cancelled') return DueState.cancelled;
    if (status == 'completed' || remaining <= 0) return DueState.completed;
    final d = daysToMaturity(now);
    if (d < 0) return DueState.overdue;
    if (d <= 30) return DueState.soon;
    return DueState.active;
  }

  String stateLabel([DateTime? now]) => switch (state(now)) {
        DueState.cancelled => 'ملغاة',
        DueState.completed => 'مكتملة',
        DueState.overdue => daysLabel(daysToMaturity(now)),
        DueState.soon => daysLabel(daysToMaturity(now)),
        DueState.active => 'نشطة',
      };

  /// [m] صف من جدول contributions مع investors(full_name)،
  /// و[paid] من عرض contribution_balances.
  factory Contribution.fromMap(Map<String, dynamic> m, {double paid = 0}) => Contribution(
        id: m['id'] as String,
        investorId: m['investor_id'] as String,
        investorName: (m['investors'] as Map<String, dynamic>?)?['full_name'] as String? ?? '',
        amount: _num(m['amount']),
        startDate: _date(m['start_date']),
        returnRate: _num(m['return_rate']),
        durationMonths: (m['duration_months'] as num).toInt(),
        maturityDate: _date(m['maturity_date']),
        returnAmount: _num(m['return_amount']),
        totalDue: _num(m['total_due']),
        status: m['status'] as String,
        notes: m['notes'] as String?,
        paid: paid,
      );
}

/// نفس معادلة قاعدة البيانات، لعرض النتيجة قبل الحفظ.
/// النسبة سنوية: العائد = المبلغ × النسبة ÷ 100 × (الأشهر ÷ 12)
class ContributionCalc {
  ContributionCalc({required this.amount, required this.rate, required this.start, required this.months});
  final double amount, rate;
  final DateTime start;
  final int months;

  double get returnAmount => (amount * rate / 100 * months / 12 * 100).roundToDouble() / 100;
  double get total => amount + returnAmount;
  DateTime get maturity => addMonths(start, months);
}

class Payment {
  Payment({
    required this.id,
    required this.contributionId,
    required this.amount,
    required this.paidOn,
    required this.kind,
    required this.method,
    this.reference,
    this.notes,
    this.investorName,
  });

  final String id, contributionId, kind, method;
  final double amount;
  final DateTime paidOn;
  final String? reference, notes, investorName;

  static const kinds = {
    'return': 'دفعة عائد',
    'partial': 'سداد جزئي',
    'final': 'سداد نهائي',
    'reversal': 'قيد تصحيح',
  };
  static const methods = {
    'bank_transfer': 'تحويل بنكي',
    'cash': 'نقداً',
    'other': 'أخرى',
  };

  String get kindLabel => kinds[kind] ?? kind;
  String get methodLabel => methods[method] ?? method;

  factory Payment.fromMap(Map<String, dynamic> m) {
    final c = m['contributions'] as Map<String, dynamic>?;
    final inv = c?['investors'] as Map<String, dynamic>?;
    return Payment(
      id: m['id'] as String,
      contributionId: m['contribution_id'] as String,
      amount: _num(m['amount']),
      paidOn: _date(m['paid_on']),
      kind: m['kind'] as String,
      method: m['method'] as String,
      reference: m['reference'] as String?,
      notes: m['notes'] as String?,
      investorName: inv?['full_name'] as String?,
    );
  }
}

/// ملخص لمجموعة مساهمات
class Totals {
  Totals(List<Contribution> list)
      : amount = list.fold(0.0, (s, c) => s + c.amount),
        totalDue = list.fold(0.0, (s, c) => s + c.totalDue),
        paid = list.fold(0.0, (s, c) => s + c.paid);
  final double amount, totalDue, paid;
  double get remaining => totalDue - paid;
  double get progress => totalDue <= 0 ? 0 : (paid / totalDue).clamp(0, 1).toDouble();
}
