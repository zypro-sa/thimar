import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/format.dart';
import '../../data/models.dart';
import 'agreement_fill.dart';

/// نسخة مجمّدة من العقد بعد تعبئته: هي ما يُعرض ويُوقَّع، ولا تتغير بعد الإرسال للتوقيع.
class ContractSnapshot {
  ContractSnapshot({
    required this.title,
    required this.intro,
    required this.clauses,
    required this.closing,
    required this.schedule,
    required this.contractNo,
    required this.date,
    required this.investorName,
    required this.signatory,
    required this.company,
  });

  final String title, intro, closing, contractNo, date, investorName, signatory, company;
  final List<AgreementClause> clauses;
  final List<ScheduleItem> schedule;

  factory ContractSnapshot.fromTemplate(
    AgreementTemplate t,
    Contribution c,
    Investor? inv,
    List<ScheduleItem> schedule, {
    DateTime? today,
  }) {
    final values = agreementValues(c, inv, schedule, today: today);
    String f(String? s) => fillAgreement(s ?? '', values).trim();
    return ContractSnapshot(
      title: f(t.title),
      intro: f(t.intro),
      clauses: [for (final x in t.clauses) AgreementClause(f(x.title), f(x.body))],
      closing: f(t.closing),
      schedule: schedule,
      contractNo: c.contractRef,
      date: values['تاريخ_الاتفاقية']!,
      investorName: values['اسم_المساهم']!,
      signatory: companySignatory,
      company: companyName,
    );
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toMap() => {
        'v': 1,
        'title': title,
        'intro': intro,
        'clauses': [for (final c in clauses) {'title': c.title, 'body': c.body}],
        'closing': closing,
        'schedule': [
          for (final s in schedule)
            {
              'seq': s.seq,
              'due': _iso(s.dueDate),
              'amount': s.amount.toStringAsFixed(2),
              'principal': s.principalPart.toStringAsFixed(2),
              'return': s.returnPart.toStringAsFixed(2),
            }
        ],
        'contract_no': contractNo,
        'date': date,
        'investor_name': investorName,
        'signatory': signatory,
        'company': company,
      };

  factory ContractSnapshot.fromMap(Map<String, dynamic> m) => ContractSnapshot(
        title: m['title'] as String? ?? '',
        intro: m['intro'] as String? ?? '',
        closing: m['closing'] as String? ?? '',
        clauses: [
          for (final e in (m['clauses'] as List? ?? const []))
            AgreementClause((e as Map)['title'] as String? ?? '', e['body'] as String? ?? '')
        ],
        schedule: [
          for (final e in (m['schedule'] as List? ?? const []))
            ScheduleItem(
              seq: ((e as Map)['seq'] as num).toInt(),
              dueDate: DateTime.parse(e['due'] as String),
              amount: double.parse('${e['amount']}'),
              principalPart: double.parse('${e['principal']}'),
              returnPart: double.parse('${e['return']}'),
            )
        ],
        contractNo: m['contract_no'] as String? ?? '',
        date: m['date'] as String? ?? '',
        investorName: m['investor_name'] as String? ?? '',
        signatory: m['signatory'] as String? ?? companySignatory,
        company: m['company'] as String? ?? companyName,
      );

  /// البصمة: SHA-256 لنص العقد بصيغة ثابتة (مفاتيح مرتبة)، تكشف أي تعديل بعد الإرسال
  String get hash => sha256.convert(utf8.encode(canonicalJson(toMap()))).toString();

  String get dateLabel => date;
}

/// JSON بمفاتيح مرتبة: نفس النص دائماً مهما كان ترتيب المفاتيح المخزنة
String canonicalJson(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canonicalJson(v[k])}').join(',')}}';
  }
  if (v is List) return '[${v.map(canonicalJson).join(',')}]';
  return jsonEncode(v);
}

/// توقيع أحد الطرفين
class ContractSignature {
  ContractSignature({
    required this.party,
    required this.signerName,
    required this.signedAt,
    required this.signaturePng,
    required this.verification,
    required this.contractHash,
    this.inPerson = false,
    this.witnessName,
    this.ip,
  });

  final String party, signerName, signaturePng, verification, contractHash;
  final DateTime signedAt;
  final bool inPerson;
  final String? witnessName, ip;

  bool get isFirst => party == 'first';

  String get verificationLabel => inPerson
      ? 'توقيع حضوري بحضور ${witnessName ?? 'موظف'} (تحقق بكلمة مرور الموظف)'
      : 'من حساب الموقّع بعد إعادة إدخال كلمة المرور';

  String get signedAtLabel {
    final l = signedAt.toLocal();
    return '${date(l)} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  factory ContractSignature.fromMap(Map<String, dynamic> m) => ContractSignature(
        party: m['party'] as String,
        signerName: m['signer_name'] as String,
        signedAt: DateTime.parse(m['signed_at'] as String),
        signaturePng: m['signature_png'] as String,
        verification: m['verification'] as String,
        contractHash: m['contract_hash'] as String,
        inPerson: m['in_person'] as bool? ?? false,
        witnessName: m['witness_name'] as String?,
        ip: m['ip'] as String?,
      );
}
