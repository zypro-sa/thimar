import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/format.dart';
import '../features/agreement/contract_snapshot.dart';
import 'models.dart';

/// كل التعامل مع قاعدة البيانات في مكان واحد.
/// الصلاحيات تُفرض في قاعدة البيانات (RLS)، فالمساهم لا يصله إلا ما يخصه.
class Repository {
  Repository(this._db);
  final SupabaseClient _db;

  String? get userId => _db.auth.currentUser?.id;

  Future<Profile?> profile() async {
    final id = userId;
    if (id == null) return null;
    final m = await _db.from('profiles').select().eq('id', id).maybeSingle();
    return m == null ? null : Profile.fromMap(m);
  }

  // ---------- الفريق ----------
  Future<List<Profile>> team() async {
    final rows = await _db.from('profiles').select().neq('role', 'investor').order('created_at', ascending: true);
    return rows.map(Profile.fromMap).toList();
  }

  Future<void> setMemberPermissions(String userId, Map<String, bool> overrides) =>
      _db.from('profiles').update({'permissions': overrides}).eq('id', userId);

  /// تغيير الدور يعيد الصلاحيات إلى افتراضيات الدور الجديد
  Future<void> setMemberRole(String userId, String role) =>
      _db.from('profiles').update({'role': role, 'permissions': <String, bool>{}}).eq('id', userId);

  Future<void> teamAdmin(Map<String, dynamic> body) async {
    final res = await _db.functions.invoke('team-admin', body: body);
    final data = res.data;
    if (data is Map && data['error'] != null) throw Exception(data['error']);
  }

  // ---------- المساهمون ----------
  Future<List<Investor>> investors() async {
    final rows = await _db.from('investors').select().order('full_name', ascending: true);
    return rows.map(Investor.fromMap).toList();
  }

  Future<Investor> investor(String id) async =>
      Investor.fromMap(await _db.from('investors').select().eq('id', id).single());

  /// سجل المساهم المرتبط بحساب المستخدم الحالي
  Future<Investor?> myInvestor() async {
    final id = userId;
    if (id == null) return null;
    final m = await _db.from('investors').select().eq('user_id', id).maybeSingle();
    return m == null ? null : Investor.fromMap(m);
  }

  Future<String> saveInvestor({
    String? id,
    required String fullName,
    String? phone,
    String? email,
    String? bankName,
    String? iban,
    String? notes,
    String? nationality,
    String? residence,
    String? nationalId,
  }) async {
    String? clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    final data = {
      'full_name': fullName.trim(),
      'phone': clean(phone),
      'email': clean(email)?.toLowerCase(),
      'bank_name': clean(bankName),
      'iban': clean(iban)?.replaceAll(' ', '').toUpperCase(),
      'notes': clean(notes),
      'nationality': clean(nationality),
      'residence': clean(residence),
      'national_id': clean(nationalId)?.replaceAll(' ', ''),
    };
    if (id == null) {
      final m = await _db.from('investors').insert(data).select('id').single();
      return m['id'] as String;
    }
    await _db.from('investors').update(data).eq('id', id);
    return id;
  }

  /// ينشئ حساب دخول للمساهم بكلمة مرور مؤقتة (عبر دالة على الخادم يستدعيها المالك فقط)
  Future<void> createInvestorAccount({required String investorId, required String password}) async {
    final res = await _db.functions.invoke(
      'create-investor-account',
      body: {'investor_id': investorId, 'password': password},
    );
    final data = res.data;
    if (data is Map && data['error'] != null) {
      throw Exception(data['error']);
    }
  }

  // ---------- المساهمات ----------
  Future<Map<String, double>> _paidMap() async {
    final rows = await _db.from('contribution_balances').select('contribution_id, paid');
    return {
      for (final r in rows)
        r['contribution_id'] as String: double.parse(r['paid'].toString()),
    };
  }

  Future<Map<String, Map<String, dynamic>>> _nextDueMap() async {
    final rows = await _db.from('contribution_next_due').select();
    return {for (final r in rows) r['contribution_id'] as String: r};
  }

  Future<List<Contribution>> contributions({String? investorId}) async {
    var q = _db.from('contributions').select('*, investors(full_name)');
    if (investorId != null) q = q.eq('investor_id', investorId);
    final paidFuture = _paidMap();
    final nextFuture = _nextDueMap();
    final List<Map<String, dynamic>> rows = await q.order('maturity_date', ascending: true);
    final paid = await paidFuture;
    final next = await nextFuture;
    return rows.map((m) => Contribution.fromMap(m, paid: paid[m['id']] ?? 0, next: next[m['id']])).toList();
  }

  Future<Contribution> contribution(String id) async {
    final m = await _db.from('contributions').select('*, investors(full_name)').eq('id', id).single();
    final b = await _db.from('contribution_balances').select('paid').eq('contribution_id', id).maybeSingle();
    final n = await _db.from('contribution_next_due').select().eq('contribution_id', id).maybeSingle();
    return Contribution.fromMap(m, paid: b == null ? 0 : double.parse(b['paid'].toString()), next: n);
  }

  Future<String> addContribution({
    required String investorId,
    required double amount,
    required DateTime startDate,
    required double returnRate,
    required int durationMonths,
    String? notes,
    String frequency = 'maturity',
    String method = 'periodic_return',
    DateTime? firstDueDate,
    List<ScheduleItem>? customSchedule,
  }) async {
    final m = await _db
        .from('contributions')
        .insert({
          'investor_id': investorId,
          'amount': amount,
          'start_date': isoDate(startDate),
          'return_rate': returnRate,
          'duration_months': durationMonths,
          'notes': (notes == null || notes.trim().isEmpty) ? null : notes.trim(),
          'payment_frequency': frequency,
          'payout_method': method,
          'first_due_date': firstDueDate == null ? null : isoDate(firstDueDate),
        })
        .select('id')
        .single();
    final id = m['id'] as String;
    if (frequency == 'custom' && customSchedule != null) await saveCustomSchedule(id, customSchedule);
    return id;
  }

  // ---------- جدول الدفعات ----------
  Future<List<ScheduleItem>> schedule(String contributionId) async {
    final rows = await _db.from('schedule_status').select().eq('contribution_id', contributionId).order('seq', ascending: true);
    return rows.map(ScheduleItem.fromMap).toList();
  }

  Future<List<ScheduleItem>> allSchedule() async {
    final rows = await _db.from('schedule_status').select().neq('status', 'paid').order('due_date', ascending: true);
    return rows.map(ScheduleItem.fromMap).toList();
  }

  /// يستبدل جدول المساهمة بجدول يدوي
  Future<void> saveCustomSchedule(String contributionId, List<ScheduleItem> items) async {
    await _db.from('payment_schedule').delete().eq('contribution_id', contributionId);
    final sorted = List.of(items)..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    await _db.from('payment_schedule').insert([
      for (var i = 0; i < sorted.length; i++)
        {
          'contribution_id': contributionId,
          'seq': i + 1,
          'due_date': isoDate(sorted[i].dueDate),
          'amount': sorted[i].amount,
          'principal_part': sorted[i].principalPart,
          'return_part': sorted[i].returnPart,
        },
    ]);
  }

  Future<void> updateScheduleItem(String id, {required DateTime dueDate, required double amount}) =>
      _db.from('payment_schedule').update({'due_date': isoDate(dueDate), 'amount': amount}).eq('id', id);

  /// تغيير طريقة السداد (قبل تسجيل أي دفعة)، فيُعاد توليد الجدول تلقائياً
  Future<void> changeScheduleSettings(String contributionId,
          {required String frequency, required String method, DateTime? firstDueDate}) =>
      _db.from('contributions').update({
        'payment_frequency': frequency,
        'payout_method': method,
        'first_due_date': firstDueDate == null ? null : isoDate(firstDueDate),
      }).eq('id', contributionId);

  Future<void> setContributionStatus(String id, String status) =>
      _db.from('contributions').update({'status': status}).eq('id', id);

  // ---------- الدفعات ----------
  Future<List<Payment>> payments({String? contributionId, int? limit}) async {
    var q = _db.from('payments').select('*, contributions(investors(full_name))');
    if (contributionId != null) q = q.eq('contribution_id', contributionId);
    var ordered = q.order('paid_on', ascending: false).order('created_at', ascending: false);
    final rows = limit != null ? await ordered.limit(limit) : await ordered;
    return rows.map(Payment.fromMap).toList();
  }

  Future<void> addPayment({
    required String contributionId,
    required double amount,
    required DateTime paidOn,
    required String kind,
    required String method,
    String? reference,
    String? notes,
    String? receiptPath,
  }) async {
    String? clean(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    await _db.from('payments').insert({
      'contribution_id': contributionId,
      'amount': amount,
      'paid_on': isoDate(paidOn),
      'kind': kind,
      'method': method,
      'reference': clean(reference),
      'notes': clean(notes),
      'receipt_path': receiptPath,
    });
  }

  // ---------- إثبات السداد ----------
  static const _proofBucket = 'payment-proofs';

  /// يرفع ملف الإثبات ويعيد مساره داخل التخزين
  Future<String> uploadProof({
    required String contributionId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'bin';
    final type = switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
    final path = '$contributionId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _db.storage.from(_proofBucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return path;
  }

  /// رابط مؤقت (10 دقائق) لعرض الإثبات
  Future<String> proofUrl(String path) => _db.storage.from(_proofBucket).createSignedUrl(path, 600);

  /// إرفاق إثبات لدفعة مسجلة مسبقاً
  Future<void> setPaymentProof(String paymentId, String path) =>
      _db.from('payments').update({'receipt_path': path}).eq('id', paymentId);

  // ---------- الاتفاقيات والاعتماد ----------
  Future<AgreementTemplate> agreementTemplate() async =>
      AgreementTemplate.fromMap(await _db.from('agreement_template').select().eq('id', 1).single());

  Future<void> saveAgreementTemplate(AgreementTemplate t) =>
      _db.from('agreement_template').update({...t.toMap(), 'updated_by': userId}).eq('id', 1);

  Future<String> uploadAgreement({
    required String contributionId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'pdf';
    final type = switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'application/pdf',
    };
    final path = '$contributionId/signed-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _db.storage.from('agreements').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    await _db.from('contributions').update({'agreement_path': path}).eq('id', contributionId);
    return path;
  }

  Future<String> agreementUrl(String path) => _db.storage.from('agreements').createSignedUrl(path, 600);

  Future<void> approveContribution(String id, {String? note}) =>
      _db.rpc('approve_contribution', params: {'p_id': id, 'p_note': note});

  Future<void> returnContribution(String id, String note) =>
      _db.rpc('return_contribution', params: {'p_id': id, 'p_note': note});

  // ---------- التوقيع الإلكتروني ----------
  Future<void> sendForSigning(String id, ContractSnapshot snap) => _db.rpc('send_for_signing', params: {
        'p_id': id,
        'p_snapshot': snap.toMap(),
        'p_hash': snap.hash,
      });

  Future<List<ContractSignature>> signatures(String contributionId) async {
    final rows = await _db
        .from('contract_signatures')
        .select()
        .eq('contribution_id', contributionId)
        .order('signed_at', ascending: true);
    return rows.map(ContractSignature.fromMap).toList();
  }

  /// يتحقق من كلمة مرور المستخدم الحالي (يجدد الجلسة، والخادم يشترط ذلك خلال 15 دقيقة)
  Future<void> confirmPassword(String password) async {
    final email = _db.auth.currentUser?.email;
    if (email == null) throw Exception('no_email');
    await _db.auth.signInWithPassword(email: email, password: password);
  }

  Future<void> signContract({
    required String contributionId,
    required String party,
    required String signaturePngBase64,
    required String hash,
    bool inPerson = false,
    String? userAgent,
  }) =>
      _db.rpc('sign_contract', params: {
        'p_id': contributionId,
        'p_party': party,
        'p_signature': signaturePngBase64,
        'p_hash': hash,
        'p_in_person': inPerson,
        'p_user_agent': userAgent,
      });

  // ---------- الإشعارات ----------
  Stream<List<AppNotification>> notificationsStream() {
    final id = userId;
    if (id == null) return Stream.value(const []);
    return _db
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', id)
        .order('created_at', ascending: false)
        .limit(100)
        .map((rows) => rows.map(AppNotification.fromMap).toList());
  }

  Future<void> markRead(String id) =>
      _db.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  Future<void> markAllRead() async {
    final id = userId;
    if (id == null) return;
    await _db
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', id)
        .isFilter('read_at', null);
  }

  Future<NotificationSettings> notificationSettings() async =>
      NotificationSettings.fromMap(await _db.from('notification_settings').select().eq('id', 1).single());

  Future<void> saveNotificationSettings(NotificationSettings s) =>
      _db.from('notification_settings').update(s.toMap()).eq('id', 1);

  Future<String?> vapidPublicKey() async {
    final m = await _db.from('app_config').select('value').eq('key', 'vapid_public').maybeSingle();
    return m?['value'] as String?;
  }

  /// حفظ اشتراك هذا الجهاز في إشعارات الجوال
  Future<void> savePushSubscription(String subscriptionJson, {String? userAgent}) async {
    final id = userId;
    if (id == null) return;
    final m = jsonDecodeMap(subscriptionJson);
    final keys = (m['keys'] as Map?) ?? const {};
    await _db.from('push_subscriptions').upsert({
      'user_id': id,
      'endpoint': m['endpoint'],
      'p256dh': keys['p256dh'],
      'auth': keys['auth'],
      'user_agent': userAgent,
    }, onConflict: 'endpoint');
  }

  Future<void> deletePushSubscription(String endpoint) =>
      _db.from('push_subscriptions').delete().eq('endpoint', endpoint);
}

Map<String, dynamic> jsonDecodeMap(String s) => (jsonDecode(s) as Map).cast<String, dynamic>();
