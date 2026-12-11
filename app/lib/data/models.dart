import '../core/format.dart';
import '../core/permissions.dart';

double _num(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.parse(v.toString()));
DateTime _date(dynamic v) => DateTime.parse(v as String);

class Profile {
  Profile({
    required this.id,
    required this.role,
    this.fullName,
    this.permissions = const {},
    this.isActive = true,
    this.jobTitle,
    this.phone,
    this.email,
  });
  final String id;
  final String role;
  final String? fullName, jobTitle, phone, email;
  final Map<String, dynamic> permissions;
  final bool isActive;

  bool get isOwner => role == 'owner';
  bool get isInvestor => role == 'investor';

  /// عضو فريق (المالك أو مدير أو موظف)
  bool get isStaff => !isInvestor;
  String get roleLabel => Perm.roles[role] ?? role;
  String get displayName => (fullName?.isNotEmpty ?? false) ? fullName! : (email ?? '—');

  /// هل لديه الصلاحية؟ (المالك له كل شيء، والمساهم لا شيء من صلاحيات الفريق)
  bool can(String key) {
    if (!isActive || isInvestor) return false;
    if (isOwner) return true;
    final v = permissions[key];
    return v is bool ? v : Perm.roleDefault(role, key);
  }

  bool isCustomized(String key) => permissions[key] is bool;

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        role: m['role'] as String,
        fullName: m['full_name'] as String?,
        permissions: (m['permissions'] as Map?)?.cast<String, dynamic>() ?? const {},
        isActive: m['is_active'] as bool? ?? true,
        jobTitle: m['job_title'] as String?,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
      );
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
    this.nationality,
    this.residence,
    this.nationalId,
  });

  final String id;
  final String fullName;
  final String? userId, phone, email, relation, bankName, iban, notes;
  final String? nationality, residence, nationalId;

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
        nationality: m['nationality'] as String?,
        residence: m['residence'] as String?,
        nationalId: m['national_id'] as String?,
      );
}

/// حالة المساهمة كما تظهر للمستخدم
enum DueState { pending, active, soon, overdue, completed, cancelled }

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
    this.paymentFrequency = 'maturity',
    this.payoutMethod = 'periodic_return',
    this.firstDueDate,
    this.nextDueDate,
    this.nextDueAmount,
    this.overdueCount = 0,
    this.installments = 1,
    this.agreementPath,
    this.approvedAt,
    this.approvalNote,
    this.contractNo,
    this.contractSnapshot,
    this.contractHash,
    this.sentForSigningAt,
    this.createdAt,
  });

  final String id, investorId, investorName, status;
  final double amount, returnRate, returnAmount, totalDue, paid;
  final int durationMonths;
  final DateTime startDate, maturityDate;
  final String? notes;
  final String paymentFrequency, payoutMethod;
  final DateTime? firstDueDate;

  /// القسط القادم غير المسدد (من جدول الدفعات)
  final DateTime? nextDueDate;
  final double? nextDueAmount;
  final int overdueCount, installments;

  /// الاتفاقية الموقعة والاعتماد
  final String? agreementPath, approvalNote;

  /// رقم العقد التسلسلي (2026-0001)، يُعيَّن تلقائياً عند الإنشاء
  final String? contractNo;

  /// العقد المجمّد بعد «إرسال للتوقيع» وبصمته
  final Map<String, dynamic>? contractSnapshot;
  final String? contractHash;
  final DateTime? sentForSigningAt;
  bool get isSentForSigning => contractSnapshot != null;

  /// رقم العقد، أو أول 8 أحرف من المعرّف للمساهمات القديمة
  String get contractRef => contractNo ?? (id.length >= 8 ? id.substring(0, 8).toUpperCase() : id);
  final DateTime? approvedAt, createdAt;
  bool get isPending => status == 'pending';

  /// تُحتسب في الإجماليات (المعتمدة فقط: نشطة أو مكتملة)
  bool get isCounted => status == 'active' || status == 'completed';

  double get remaining => totalDue - paid;
  double get progress => totalDue <= 0 ? 0 : (paid / totalDue).clamp(0, 1).toDouble();
  bool get hasSchedule => installments > 1;

  /// تاريخ الدفعة القادمة، أو تاريخ الاستحقاق إن لم يوجد جدول
  DateTime get dueDate => nextDueDate ?? maturityDate;

  /// مبلغ الدفعة القادمة، أو المتبقي كاملاً
  double get dueAmount => nextDueAmount ?? remaining;

  int daysToMaturity([DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return dueDate.difference(today).inDays;
  }

  DueState state([DateTime? now]) {
    if (status == 'cancelled') return DueState.cancelled;
    if (status == 'pending') return DueState.pending;
    if (status == 'completed' || remaining <= 0) return DueState.completed;
    if (overdueCount > 0) return DueState.overdue;
    final d = daysToMaturity(now);
    if (d < 0) return DueState.overdue;
    if (d <= 30) return DueState.soon;
    return DueState.active;
  }

  String stateLabel([DateTime? now]) => switch (state(now)) {
        DueState.cancelled => 'ملغاة',
        DueState.pending => 'بانتظار الاعتماد',
        DueState.completed => 'مكتملة',
        DueState.overdue => overdueCount > 1 ? '$overdueCount أقساط متأخرة' : daysLabel(daysToMaturity(now)),
        DueState.soon => daysLabel(daysToMaturity(now)),
        DueState.active => 'نشطة',
      };

  static const frequencies = {
    'maturity': 'دفعة واحدة عند الاستحقاق',
    'monthly': 'شهري',
    'quarterly': 'ربع سنوي',
    'semiannual': 'نصف سنوي',
    'annual': 'سنوي',
    'custom': 'جدول يدوي',
  };
  static const methods = {
    'periodic_return': 'عائد دوري ورأس المال في النهاية',
    'equal': 'أقساط متساوية',
  };

  String get frequencyLabel => frequencies[paymentFrequency] ?? paymentFrequency;
  String get scheduleLabel => switch (paymentFrequency) {
        'maturity' => frequencyLabel,
        'custom' => '$frequencyLabel · $installments دفعات',
        _ => '$frequencyLabel · ${methods[payoutMethod] ?? ''}',
      };

  /// [m] صف من جدول contributions مع investors(full_name)،
  /// و[paid] من عرض contribution_balances، و[next] من عرض contribution_next_due.
  factory Contribution.fromMap(Map<String, dynamic> m, {double paid = 0, Map<String, dynamic>? next}) => Contribution(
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
        paymentFrequency: m['payment_frequency'] as String? ?? 'maturity',
        payoutMethod: m['payout_method'] as String? ?? 'periodic_return',
        firstDueDate: m['first_due_date'] == null ? null : _date(m['first_due_date']),
        nextDueDate: next?['next_due_date'] == null ? null : _date(next!['next_due_date']),
        nextDueAmount: next?['next_due_amount'] == null ? null : _num(next!['next_due_amount']),
        overdueCount: (next?['overdue_count'] as num?)?.toInt() ?? 0,
        installments: (next?['installments'] as num?)?.toInt() ?? 1,
        agreementPath: m['agreement_path'] as String?,
        approvedAt: m['approved_at'] == null ? null : DateTime.parse(m['approved_at'] as String).toLocal(),
        approvalNote: m['approval_note'] as String?,
        contractNo: m['contract_no'] as String?,
        contractSnapshot: (m['contract_snapshot'] as Map?)?.cast<String, dynamic>(),
        contractHash: m['contract_hash'] as String?,
        sentForSigningAt: m['sent_for_signing_at'] == null ? null : DateTime.parse(m['sent_for_signing_at'] as String).toLocal(),
        createdAt: m['created_at'] == null ? null : DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

/// قسط في جدول الدفعات، مع ما سُدد منه (من عرض schedule_status)
class ScheduleItem {
  ScheduleItem({
    required this.seq,
    required this.dueDate,
    required this.amount,
    this.id,
    this.contributionId,
    this.principalPart = 0,
    this.returnPart = 0,
    this.paidAmount = 0,
    this.status = 'upcoming',
  });

  final String? id, contributionId;
  final int seq;
  final DateTime dueDate;
  final double amount, principalPart, returnPart, paidAmount;
  final String status;

  double get remaining => amount - paidAmount;

  static const statuses = {
    'paid': 'مسدد',
    'partial': 'مسدد جزئياً',
    'due': 'مستحق اليوم',
    'overdue': 'متأخر',
    'upcoming': 'قادم',
  };
  String get statusLabel => statuses[status] ?? status;

  factory ScheduleItem.fromMap(Map<String, dynamic> m) => ScheduleItem(
        id: m['id'] as String?,
        contributionId: m['contribution_id'] as String?,
        seq: (m['seq'] as num).toInt(),
        dueDate: _date(m['due_date']),
        amount: _num(m['amount']),
        principalPart: _num(m['principal_part']),
        returnPart: _num(m['return_part']),
        paidAmount: _num(m['paid_amount']),
        status: m['status'] as String? ?? 'upcoming',
      );
}

/// توليد جدول الدفعات للمعاينة قبل الحفظ (يطابق private.build_schedule في قاعدة البيانات)
class ScheduleCalc {
  static const _steps = {'monthly': 1, 'quarterly': 3, 'semiannual': 6, 'annual': 12};

  static List<ScheduleItem> build({
    required double amount,
    required double rate,
    required DateTime start,
    required int months,
    required String frequency,
    required String method,
    DateTime? firstDue,
  }) {
    if (months <= 0 || amount <= 0) return const [];
    final calc = ContributionCalc(amount: amount, rate: rate, start: start, months: months);
    final maturity = calc.maturity;
    final totalReturn = calc.returnAmount;
    final total = calc.total;
    double r2(double v) => (v * 100).roundToDouble() / 100;

    if (frequency == 'maturity' || frequency == 'custom' || !_steps.containsKey(frequency)) {
      return [ScheduleItem(seq: 1, dueDate: maturity, amount: total, principalPart: amount, returnPart: totalReturn)];
    }
    final step = _steps[frequency]!;
    final dates = <DateTime>[];
    for (var k = 1;; k++) {
      final d = firstDue == null ? addMonths(start, step * k) : addMonths(firstDue, step * (k - 1));
      if (!d.isBefore(maturity)) break;
      dates.add(d);
    }
    dates.add(maturity);
    final n = dates.length;

    final out = <ScheduleItem>[];
    var prev = start;
    double accRet = 0, accAmt = 0, accPr = 0;
    for (var k = 1; k <= n; k++) {
      final d = dates[k - 1];
      double amt, pr;
      if (method == 'equal') {
        if (k < n) {
          amt = r2(total / n);
          pr = r2(amt * amount / total);
        } else {
          amt = r2(total - accAmt);
          pr = r2(amount - accPr);
        }
      } else {
        double ret;
        if (k < n) {
          final mk = ((d.year * 12 + d.month) - (prev.year * 12 + prev.month)).clamp(1, 1 << 30);
          ret = r2(totalReturn * mk / months);
          amt = ret;
          pr = 0;
        } else {
          ret = r2(totalReturn - accRet);
          amt = r2(ret + amount);
          pr = amount;
        }
        accRet += ret;
      }
      accAmt += amt;
      accPr += pr;
      if (amt > 0) {
        out.add(ScheduleItem(seq: k, dueDate: d, amount: amt, principalPart: pr, returnPart: r2(amt - pr)));
      }
      prev = d;
    }
    return out;
  }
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
    this.receiptPath,
  });

  final String id, contributionId, kind, method;
  final double amount;
  final DateTime paidOn;
  final String? reference, notes, investorName, receiptPath;
  bool get hasReceipt => receiptPath != null;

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
      receiptPath: m['receipt_path'] as String?,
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

/// إشعار داخل التطبيق
class AppNotification {
  AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.createdAt,
    this.body,
    this.url,
    this.readAt,
  });

  final String id, kind, title;
  final String? body, url;
  final DateTime createdAt;
  final DateTime? readAt;
  bool get isRead => readAt != null;

  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: m['id'] as String,
        kind: m['kind'] as String,
        title: m['title'] as String,
        body: m['body'] as String?,
        url: m['url'] as String?,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        readAt: m['read_at'] == null ? null : DateTime.parse(m['read_at'] as String).toLocal(),
      );
}

/// إعدادات التنبيهات (يتحكم بها المالك)
class NotificationSettings {
  NotificationSettings({
    required this.remindDays,
    this.installmentRemindDays = const [3],
    required this.notifyOwner,
    required this.notifyInvestor,
    required this.notifyOnPayment,
    required this.overdueReminders,
  });

  final List<int> remindDays;
  final List<int> installmentRemindDays;
  final bool notifyOwner, notifyInvestor, notifyOnPayment, overdueReminders;

  factory NotificationSettings.fromMap(Map<String, dynamic> m) => NotificationSettings(
        remindDays: ((m['remind_days'] as List?) ?? const []).map((e) => (e as num).toInt()).toList()..sort((a, b) => b.compareTo(a)),
        installmentRemindDays: ((m['installment_remind_days'] as List?) ?? const [3]).map((e) => (e as num).toInt()).toList()
          ..sort((a, b) => b.compareTo(a)),
        notifyOwner: m['notify_owner'] as bool? ?? true,
        notifyInvestor: m['notify_investor'] as bool? ?? true,
        notifyOnPayment: m['notify_on_payment'] as bool? ?? true,
        overdueReminders: m['overdue_reminders'] as bool? ?? true,
      );

  NotificationSettings copyWith({
    List<int>? remindDays,
    List<int>? installmentRemindDays,
    bool? notifyOwner,
    bool? notifyInvestor,
    bool? notifyOnPayment,
    bool? overdueReminders,
  }) =>
      NotificationSettings(
        remindDays: remindDays ?? this.remindDays,
        installmentRemindDays: installmentRemindDays ?? this.installmentRemindDays,
        notifyOwner: notifyOwner ?? this.notifyOwner,
        notifyInvestor: notifyInvestor ?? this.notifyInvestor,
        notifyOnPayment: notifyOnPayment ?? this.notifyOnPayment,
        overdueReminders: overdueReminders ?? this.overdueReminders,
      );

  Map<String, dynamic> toMap() => {
        'remind_days': remindDays,
        'installment_remind_days': installmentRemindDays,
        'notify_owner': notifyOwner,
        'notify_investor': notifyInvestor,
        'notify_on_payment': notifyOnPayment,
        'overdue_reminders': overdueReminders,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

/// قالب الاتفاقية: بنود ثابتة ومتغيرات {{...}}
class AgreementTemplate {
  AgreementTemplate({required this.title, this.intro, this.clauses = const [], this.closing});
  final String title;
  final String? intro, closing;
  final List<AgreementClause> clauses;

  factory AgreementTemplate.fromMap(Map<String, dynamic> m) => AgreementTemplate(
        title: m['title'] as String? ?? 'اتفاقية مساهمة',
        intro: m['intro'] as String?,
        closing: m['closing'] as String?,
        clauses: ((m['clauses'] as List?) ?? const [])
            .map((e) => AgreementClause((e as Map)['title'] as String? ?? '', e['body'] as String? ?? ''))
            .toList(),
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'intro': intro,
        'closing': closing,
        'clauses': [for (final c in clauses) {'title': c.title, 'body': c.body}],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

class AgreementClause {
  AgreementClause(this.title, this.body);
  final String title, body;
}
