// يفتح كل شاشة ببيانات تجريبية على مقاس جوال، بالوضعين النهاري والليلي،
// للتأكد من عدم وجود أخطاء عرض (تجاوز المساحة، استثناءات) قبل النشر.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thimar/core/theme.dart';
import 'package:thimar/data/models.dart';
import 'package:thimar/data/providers.dart';
import 'package:thimar/features/agreement/contract_snapshot.dart';
import 'package:thimar/features/agreement/sign_screen.dart';
import 'package:thimar/features/agreement/template_editor_screen.dart';
import 'package:thimar/features/contribution/contribution_detail_screen.dart';
import 'package:thimar/features/investor/portfolio_screen.dart';
import 'package:thimar/features/notifications/notification_settings_screen.dart';
import 'package:thimar/features/notifications/notifications_screen.dart';
import 'package:thimar/features/owner/contribution_form_screen.dart';
import 'package:thimar/features/owner/investor_form_screen.dart';
import 'package:thimar/features/owner/investor_profile_screen.dart';
import 'package:thimar/features/owner/investors_screen.dart';
import 'package:thimar/features/owner/owner_home_screen.dart';
import 'package:thimar/features/owner/payments_screen.dart';
import 'package:thimar/features/owner/reports_screen.dart';
import 'package:thimar/features/profile/profile_screen.dart';
import 'package:thimar/features/team/team_screen.dart';

final _now = DateTime.now();

Contribution _c(String id, String inv, String name, double amount, int months, DateTime start, double paid,
    {String status = 'active', String? agreementPath, String? approvalNote, Map<String, dynamic>? snapshot, String? hash}) {
  final ret = amount * 12 / 100 * months / 12;
  return Contribution(
    id: id, investorId: inv, investorName: name, amount: amount, startDate: start, returnRate: 12,
    durationMonths: months, maturityDate: DateTime(start.year, start.month + months, start.day),
    returnAmount: ret, totalDue: amount + ret, status: status, paid: paid,
    agreementPath: agreementPath, approvalNote: approvalNote, contractSnapshot: snapshot, contractHash: hash,
    notes: id == '1' ? 'ملاحظة تجريبية طويلة قليلاً للتأكد من التفاف النص داخل الصف' : null,
  );
}

final _investors = [
  Investor(id: 'a', fullName: 'محمد عبدالله الأحمد', phone: '0500000000', email: 'a@example.com',
      userId: 'u1', bankName: 'البنك الأهلي', iban: 'SA0000000000000000000000',
      nationality: 'سعودي', residence: 'محافظة الجبيل', nationalId: '1000000001'),
  Investor(id: 'b', fullName: 'عبدالرحمن سالم', email: 'b@example.com'),
  Investor(id: 'c', fullName: 'فهد ناصر'),
];

final _contributions = [
  _c('1', 'a', 'محمد عبدالله الأحمد', 100000, 12, DateTime(_now.year - 1, _now.month, _now.day + 6), 28000),
  _c('2', 'b', 'عبدالرحمن سالم', 1250000, 18, DateTime(_now.year - 1, _now.month - 5, 10), 112000),
  _c('3', 'c', 'فهد ناصر', 200000, 24, DateTime(_now.year, _now.month - 6, 15), 24000),
  _c('4', 'a', 'محمد عبدالله الأحمد', 50000, 6, DateTime(_now.year - 1, 1, 1), 53000),
  _c('5', 'b', 'عبدالرحمن سالم', 75000, 12, DateTime(_now.year - 1, _now.month - 2, 1), 0),
  _c('6', 'c', 'فهد ناصر', 300000, 12, DateTime(_now.year, _now.month, 1), 0, status: 'pending'),
  _c('7', 'b', 'عبدالرحمن سالم', 80000, 6, DateTime(_now.year, _now.month, 1), 0,
      status: 'pending', agreementPath: '7/signed.pdf', approvalNote: 'التوقيع غير واضح في الصفحة الثانية'),
  _c('8', 'a', 'محمد عبدالله الأحمد', 150000, 12, DateTime(_now.year, _now.month, 1), 0,
      status: 'pending', snapshot: _snap.toMap(), hash: _snap.hash),
];

final _snap = ContractSnapshot(
  title: 'عقد استثمار',
  intro: 'إنه في يوم 11/12/2026 تم تحرير هذا العقد بين مؤسسة أفنار ومحمد عبدالله الأحمد.',
  clauses: [for (var i = 0; i < 8; i++) AgreementClause('بند ${i + 1}', 'نص البند ${'طويل ' * 30}')],
  closing: '',
  schedule: [ScheduleItem(seq: 1, dueDate: DateTime(2027, 3, 1), amount: 50000)],
  contractNo: '2026-0008',
  date: '11/12/2026',
  investorName: 'محمد عبدالله الأحمد',
  signatory: 'مبارك بن راشد بن علي الغنام',
  company: 'مؤسسة أفنار للعقارات والمقاولات',
);

final _sigs = [
  ContractSignature(party: 'first', signerName: 'مبارك بن راشد بن علي الغنام', signedAt: DateTime(2026, 12, 11, 10),
      signaturePng: 'x', verification: 'password', contractHash: _snap.hash),
];

final _payments = [
  Payment(id: 'p1', contributionId: '1', amount: 7000, paidOn: _now, kind: 'return', method: 'bank_transfer',
      investorName: 'محمد عبدالله الأحمد'),
  Payment(id: 'p2', contributionId: '1', amount: 21000, paidOn: _now, kind: 'partial', method: 'cash',
      investorName: 'محمد عبدالله الأحمد', receiptPath: '1/proof.jpg', reference: 'TRX-55821'),
  Payment(id: 'p3', contributionId: '2', amount: -500, paidOn: _now, kind: 'reversal', method: 'other',
      investorName: 'عبدالرحمن سالم'),
];

List<Override> _overrides({bool owner = true}) => [
      profileProvider.overrideWith((ref) async => Profile(id: 'u0', role: owner ? 'owner' : 'investor', fullName: 'المالك', email: 'info@afnaar.sa')),
      investorsProvider.overrideWith((ref) async => _investors),
      investorProvider.overrideWith((ref, id) async => _investors.firstWhere((i) => i.id == id)),
      myInvestorProvider.overrideWith((ref) async => _investors.first),
      contributionsProvider.overrideWith((ref) async => owner ? _contributions : _contributions.where((c) => c.investorId == 'a').toList()),
      investorContributionsProvider.overrideWith((ref, id) async => _contributions.where((c) => c.investorId == id).toList()),
      contributionProvider.overrideWith((ref, id) async => _contributions.firstWhere((c) => c.id == id)),
      paymentsProvider.overrideWith((ref, id) async => _payments.where((p) => p.contributionId == id).toList()),
      recentPaymentsProvider.overrideWith((ref) async => _payments),
      allPaymentsProvider.overrideWith((ref) async => _payments),
      notificationsProvider.overrideWith((ref) => Stream.value(_notifications)),
      notificationSettingsProvider.overrideWith((ref) async => NotificationSettings(
          remindDays: [30, 7, 1], notifyOwner: true, notifyInvestor: true, notifyOnPayment: true, overdueReminders: true)),
      vapidKeyProvider.overrideWith((ref) async => 'test-key'),
      teamProvider.overrideWith((ref) async => _team),
      scheduleProvider.overrideWith((ref, id) async => _schedule.where((x) => x.contributionId == id).toList()),
      agreementTemplateProvider.overrideWith((ref) async => AgreementTemplate(
            title: 'اتفاقية مساهمة',
            intro: 'أبرمت هذه الاتفاقية بتاريخ {{تاريخ_الاتفاقية}} بين {{اسم_المؤسسة}} و{{اسم_المساهم}}.',
            clauses: [
              AgreementClause('مبلغ المساهمة', 'يساهم الطرف الثاني بمبلغ {{مبلغ_المساهمة}} ({{مبلغ_المساهمة_كتابة}}).'),
              AgreementClause('العائد', 'نسبة عائد سنوية {{نسبة_العائد}}.'),
            ],
            closing: 'والله ولي التوفيق.',
          )),
      signaturesProvider.overrideWith((ref, id) async => id == '8' ? _sigs : const []),
      openScheduleProvider.overrideWith((ref) async => _schedule.where((x) => x.status != 'paid').toList()),
    ];

final _schedule = [
  ScheduleItem(id: 's1', contributionId: '1', seq: 1, dueDate: _now.subtract(const Duration(days: 60)), amount: 3000,
      paidAmount: 3000, status: 'paid'),
  ScheduleItem(id: 's2', contributionId: '1', seq: 2, dueDate: _now.subtract(const Duration(days: 5)), amount: 3000,
      paidAmount: 1000, status: 'overdue'),
  ScheduleItem(id: 's3', contributionId: '1', seq: 3, dueDate: _now.add(const Duration(days: 25)), amount: 3000),
  ScheduleItem(id: 's4', contributionId: '1', seq: 4, dueDate: _now.add(const Duration(days: 120)), amount: 103000,
      principalPart: 100000),
];

final _team = [
  Profile(id: 'u0', role: 'owner', fullName: 'المالك', email: 'info@afnaar.sa'),
  Profile(id: 'u2', role: 'manager', fullName: 'سارة المدير', email: 'm@afnaar.sa', jobTitle: 'مديرة مالية',
      permissions: {'team.add': true}),
  Profile(id: 'u3', role: 'employee', fullName: 'خالد الموظف', email: 'e@afnaar.sa', phone: '0550000000'),
  Profile(id: 'u4', role: 'employee', fullName: 'عضو موقوف', email: 'x@afnaar.sa', isActive: false),
];

final _notifications = [
  AppNotification(id: 'n1', kind: 'due', title: 'استحقاق بعد 30 يوماً: محمد عبدالله الأحمد',
      body: 'المبلغ المتبقي 84,000 ر.س · تاريخ الاستحقاق 10/01/2027', url: '/contributions/1', createdAt: _now),
  AppNotification(id: 'n2', kind: 'payment', title: 'تم تسجيل دفعة لك', body: 'دفعة عائد بمبلغ 7,000 ر.س',
      url: '/contributions/1', createdAt: _now.subtract(const Duration(days: 2)), readAt: _now),
  AppNotification(id: 'n3', kind: 'overdue', title: 'متأخر 7 يوماً: فهد ناصر', createdAt: _now.subtract(const Duration(days: 9))),
];

Future<void> _pump(WidgetTester tester, Widget screen, {bool dark = false, bool owner = true}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: _overrides(owner: owner),
    child: MaterialApp(
      theme: buildTheme(Brightness.light, googleFonts: false),
      darkTheme: buildTheme(Brightness.dark, googleFonts: false),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: screen),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final screens = <String, (Widget, bool)>{
    'الرئيسية (المالك)': (const OwnerHomeScreen(), true),
    'المساهمون': (const InvestorsScreen(), true),
    'الدفعات': (const PaymentsScreen(), true),
    'التقارير': (const ReportsScreen(), true),
    'ملف المساهم': (const InvestorProfileScreen(investorId: 'a'), true),
    'ملف مساهم بلا حساب': (const InvestorProfileScreen(investorId: 'b'), true),
    'تفاصيل المساهمة': (const ContributionDetailScreen(contributionId: '1'), true),
    'مساهمة مكتملة': (const ContributionDetailScreen(contributionId: '4'), true),
    'مساهمة بانتظار الاتفاقية': (const ContributionDetailScreen(contributionId: '6'), true),
    'مساهمة مرفقة الاتفاقية مع ملاحظة': (const ContributionDetailScreen(contributionId: '7'), true),
    'قالب الاتفاقية': (const TemplateEditorScreen(), true),
    'مساهمة مرسلة للتوقيع (المالك)': (const ContributionDetailScreen(contributionId: '8'), true),
    'مساهمة مرسلة للتوقيع (المساهم)': (const ContributionDetailScreen(contributionId: '8'), false),
    'شاشة التوقيع (المساهم)': (const SignScreen(contributionId: '8', party: 'second'), false),
    'شاشة التوقيع الحضوري': (const SignScreen(contributionId: '8', party: 'second', inPerson: true), true),
    'مساهمة جديدة': (const ContributionFormScreen(investorId: 'a'), true),
    'مساهم جديد': (const InvestorFormScreen(), true),
    'تعديل مساهم': (const InvestorFormScreen(investorId: 'a'), true),
    'الإشعارات': (const NotificationsScreen(), true),
    'إعدادات الإشعارات (المالك)': (const NotificationSettingsScreen(), true),
    'إعدادات الإشعارات (المساهم)': (const NotificationSettingsScreen(), false),
    'الملف الشخصي (المالك)': (const ProfileScreen(), true),
    'الملف الشخصي (المساهم)': (const ProfileScreen(), false),
    'الفريق': (const TeamScreen(), true),
    'عضو (مدير مخصص)': (const MemberScreen(userId: 'u2'), true),
    'عضو (المالك)': (const MemberScreen(userId: 'u0'), true),
    'محفظتي (المساهم)': (const PortfolioScreen(), false),
    'تفاصيل المساهمة (المساهم)': (const ContributionDetailScreen(contributionId: '1'), false),
  };

  for (final dark in [false, true]) {
    for (final e in screens.entries) {
      testWidgets('${e.key} · ${dark ? 'ليلي' : 'نهاري'}', (tester) async {
        await _pump(tester, e.value.$1, dark: dark, owner: e.value.$2);
        expect(tester.takeException(), isNull);
        // التمرير لآخر الصفحة لكشف أي خطأ في الأجزاء السفلية
        final scrollables = find.byType(Scrollable);
        if (scrollables.evaluate().isNotEmpty) {
          await tester.drag(scrollables.first, const Offset(0, -3000));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('نافذة تسجيل دفعة تفتح وتتحقق من المبلغ', (tester) async {
    await _pump(tester, const ContributionDetailScreen(contributionId: '1'));
    await tester.tap(find.text('تسجيل دفعة'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ الدفعة'), findsOneWidget);
    await tester.tap(find.text('سداد نهائي'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حفظ الدفعة'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('تفاصيل دفعة لها إثبات', (tester) async {
    await _pump(tester, const ContributionDetailScreen(contributionId: '1'));
    await tester.scrollUntilVisible(find.text('سداد جزئي'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('سداد جزئي').first);
    await tester.pumpAndSettle();
    expect(find.text('عرض إثبات السداد'), findsOneWidget);
    expect(find.text('TRX-55821'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('مساهمة جديدة: جدول دفعات ربع سنوي', (tester) async {
    await _pump(tester, const ContributionFormScreen(investorId: 'a'));
    final list = find.byType(Scrollable).first;
    await tester.enterText(find.widgetWithText(TextFormField, 'مبلغ المساهمة (ر.س)'), '100000');
    await tester.enterText(find.widgetWithText(TextFormField, 'العائد السنوي %'), '12');
    await tester.scrollUntilVisible(find.text('ربع سنوي'), 200, scrollable: list);
    await tester.ensureVisible(find.text('ربع سنوي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ربع سنوي'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('103,000'), 200, scrollable: list);
    expect(find.text('103,000'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('أقساط متساوية'), -200, scrollable: list);
    await tester.ensureVisible(find.text('أقساط متساوية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أقساط متساوية'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('28,000').first, 200, scrollable: list);
    expect(find.text('28,000'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('مساهمة جديدة: الحساب التلقائي بالنسبة السنوية', (tester) async {
    await _pump(tester, const ContributionFormScreen(investorId: 'a'));
    final list = find.byType(Scrollable).first;
    await tester.enterText(find.widgetWithText(TextFormField, 'مبلغ المساهمة (ر.س)'), '100000');
    await tester.enterText(find.widgetWithText(TextFormField, 'العائد السنوي %'), '12');
    await tester.ensureVisible(find.text('18 شهراً'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('18 شهراً'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('118,000 ر.س'), 200, scrollable: list);
    expect(find.text('18,000 ر.س'), findsOneWidget);
    expect(find.text('118,000 ر.س'), findsOneWidget);
  });

  testWidgets('التقارير: اختيار مساهم يحوّلها إلى كشف حساب', (tester) async {
    await _pump(tester, const ReportsScreen());
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فهد ناصر').last);
    await tester.pumpAndSettle();
    expect(find.text('كشف حساب'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('مساهمة معلّقة: خطوات الاعتماد وزر الاعتماد معطّل قبل الإرفاق', (tester) async {
    await _pump(tester, const ContributionDetailScreen(contributionId: '6'));
    expect(find.text('بانتظار الاعتماد'), findsWidgets);
    expect(find.text('أو: إرفاق نسخة موقعة يدوياً'), findsOneWidget);
    expect(find.text('إرسال للتوقيع الإلكتروني'), findsOneWidget);
    final approve = tester.widget<ButtonStyleButton>(
        find.ancestor(of: find.text('اعتماد'), matching: find.bySubtype<ButtonStyleButton>()).first);
    expect(approve.onPressed, isNull);
    expect(find.text('تسجيل دفعة'), findsNothing);
  });

  testWidgets('محرر القالب: إضافة بند تفعّل الحفظ', (tester) async {
    await _pump(tester, const TemplateEditorScreen());
    expect(find.text('البند الأول'), findsOneWidget);
    expect(find.text('محفوظ'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('إضافة بند'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    expect(find.text('البند الثالث'), findsOneWidget);
    expect(find.text('حفظ القالب'), findsOneWidget);
  });

  testWidgets('شاشة التوقيع: الإقرار يتفعّل بعد التمرير لآخر العقد', (tester) async {
    await _pump(tester, const SignScreen(contributionId: '8', party: 'second'), owner: false);
    expect(find.text('مرّر لآخر العقد لتفعيل الإقرار'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(find.textContaining('أقر بأني قرأت العقد'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    final btn = tester.widget<ButtonStyleButton>(
        find.ancestor(of: find.textContaining('توقيع العقد'), matching: find.bySubtype<ButtonStyleButton>()).first);
    expect(btn.onPressed, isNotNull);
  });

  testWidgets('المساهم يرى «عقد بانتظار توقيعك» وزر التوقيع', (tester) async {
    await _pump(tester, const ContributionDetailScreen(contributionId: '8'), owner: false);
    expect(find.text('عقد بانتظار توقيعك'), findsOneWidget);
    expect(find.text('توقيع'), findsOneWidget);
  });
}
