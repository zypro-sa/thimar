/// كتالوج الصلاحيات، ومطابق لدالة private.role_default_perm في قاعدة البيانات.
class Perm {
  static const investorsView = 'investors.view';
  static const investorsAdd = 'investors.add';
  static const investorsEdit = 'investors.edit';
  static const contributionsView = 'contributions.view';
  static const contributionsAdd = 'contributions.add';
  static const contributionsEdit = 'contributions.edit';
  static const contributionsApprove = 'contributions.approve';
  static const agreementEdit = 'agreement.edit';
  static const paymentsView = 'payments.view';
  static const paymentsAdd = 'payments.add';
  static const reportsView = 'reports.view';
  static const reportsExport = 'reports.export';
  static const teamView = 'team.view';
  static const teamAdd = 'team.add';
  static const teamEdit = 'team.edit';

  static const _manager = {
    investorsView, investorsAdd, investorsEdit,
    contributionsView, contributionsAdd, contributionsEdit, contributionsApprove,
    paymentsView, paymentsAdd,
    reportsView, reportsExport,
    teamView,
  };
  static const _employee = {investorsView, contributionsView, paymentsView, paymentsAdd};

  static bool roleDefault(String role, String key) => switch (role) {
        'owner' => true,
        'manager' => _manager.contains(key),
        'employee' => _employee.contains(key),
        _ => false,
      };

  static const roles = {
    'owner': 'المالك',
    'manager': 'مدير',
    'employee': 'موظف',
    'investor': 'مساهم',
  };

  static const roleNotes = {
    'manager': 'يدير المساهمين والمساهمات والدفعات ويرى التقارير',
    'employee': 'يطّلع على البيانات ويسجّل الدفعات فقط',
  };

  static const modules = [
    PermModule('المساهمون', 'investors', [
      PermItem('view', 'عرض', 'يرى قائمة المساهمين وملفاتهم وبياناتهم البنكية'),
      PermItem('add', 'إضافة', 'يضيف مساهماً جديداً'),
      PermItem('edit', 'تعديل', 'يعدّل بيانات المساهم وينشئ له حساب دخول'),
    ]),
    PermModule('المساهمات', 'contributions', [
      PermItem('view', 'عرض', 'يرى كل المساهمات وأرصدتها والاستحقاقات'),
      PermItem('add', 'إضافة', 'يسجّل مساهمة جديدة'),
      PermItem('edit', 'تعديل الحالة', 'يغلق المساهمة أو يلغيها أو يعيد فتحها'),
      PermItem('approve', 'اعتماد', 'يعتمد المساهمة بعد إرفاق الاتفاقية الموقعة فتصبح نشطة'),
    ]),
    PermModule('الدفعات', 'payments', [
      PermItem('view', 'عرض', 'يرى سجل الدفعات وإثباتات السداد'),
      PermItem('add', 'تسجيل', 'يسجّل دفعة ويرفق إثبات السداد'),
    ]),
    PermModule('التقارير', 'reports', [
      PermItem('view', 'عرض', 'يفتح تبويب التقارير'),
      PermItem('export', 'تصدير PDF', 'يصدّر التقارير وكشوف الحساب'),
    ]),
    PermModule('الإعدادات', 'agreement', [
      PermItem('edit', 'قالب الاتفاقية', 'يعدّل بنود قالب اتفاقية المساهمة'),
    ]),
    PermModule('الفريق', 'team', [
      PermItem('view', 'عرض', 'يرى أعضاء الفريق وصلاحياتهم'),
      PermItem('add', 'إضافة', 'يضيف عضواً جديداً'),
      PermItem('edit', 'تعديل', 'يعدّل الأدوار والصلاحيات ويوقف الأعضاء'),
    ]),
  ];
}

class PermModule {
  const PermModule(this.label, this.key, this.items);
  final String label, key;
  final List<PermItem> items;
  String keyOf(String action) => '$key.$action';
}

class PermItem {
  const PermItem(this.action, this.label, this.note);
  final String action, label, note;
}
