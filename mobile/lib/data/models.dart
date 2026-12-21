// Shapes of the rows the app reads (see supabase/migrations and the web
// app's data/personMapping.js, which these follow).

typedef DbRow = Map<String, dynamic>;

String? _s(Object? v) => v == null || (v is String && v.trim().isEmpty) ? null : v.toString();
num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

class School {
  School(this.raw);
  final DbRow raw;
  String get id => raw['id'] as String;
  String get name => raw['name'] as String? ?? '';
  String get slug => raw['slug'] as String? ?? '';
}

class Membership {
  Membership({required this.role, required this.school, this.fullName});
  final String role;
  final School school;
  final String? fullName;
}

class AcademicSession {
  AcademicSession(this.raw);
  final DbRow raw;
  String get id => raw['id'] as String;
  String get name => raw['name'] as String? ?? '';
  String? get startsOn => raw['starts_on'] as String?;
  String? get endsOn => raw['ends_on'] as String?;
}

class Grade {
  Grade(this.code, this.label, this.sort, [this.sections = const []]);
  final String code;
  final String label;
  final num sort;
  final List<String> sections; // the school's own sections for the grade
}

// Fee status from a fee_student_totals row, the same rule as the web app's
// feeFields(): "due" when something is due by today, "overdue" when it has
// been due for over 15 days, "paid" when everything due so far is paid.
class Fees {
  Fees(DbRow t)
      : dueNow = _n(t['due_now']),
        billed = _n(t['billed']),
        paid = _n(t['paid']),
        balance = _n(t['balance']),
        nextDue = _s(t['next_due_date']);
  final num dueNow, billed, paid, balance;
  final String? nextDue;

  String get status {
    if (dueNow > 0) {
      final since = DateTime.now().subtract(const Duration(days: 15));
      final next = nextDue == null ? null : DateTime.tryParse(nextDue!);
      return next != null && next.isBefore(since) ? 'overdue' : 'due';
    }
    return billed > 0 ? 'paid' : 'unknown';
  }
}

class Student {
  Student(DbRow student, DbRow enrolment, DbRow? dues)
      : raw = {...student, ...?_private(student)},
        klass = _s(enrolment['class']) ?? '',
        section = _s(enrolment['section']),
        rollNo = _s(enrolment['roll_no']),
        stream = _s(enrolment['stream']),
        enrolStatus = _s(enrolment['status']) ?? 'active',
        fees = dues == null ? null : Fees(dues);

  Student._(this.raw, this.klass, this.section, this.rollNo, this.stream, this.enrolStatus, this.fees, this.photoSrc);

  // This student after an edit: [fields] are saved columns (students and
  // student_private), [enrolment] this session's class columns.
  Student edited(DbRow fields, DbRow enrolment) => Student._(
    {...raw, ...fields},
    enrolment.containsKey('class') ? _s(enrolment['class']) ?? '' : klass,
    enrolment.containsKey('section') ? _s(enrolment['section']) : section,
    enrolment.containsKey('roll_no') ? _s(enrolment['roll_no']) : rollNo,
    enrolment.containsKey('stream') ? _s(enrolment['stream']) : stream,
    enrolment.containsKey('status') ? _s(enrolment['status']) ?? 'active' : enrolStatus,
    fees,
    photoSrc,
  );

  // student_private comes embedded as an object or a one-item list.
  static DbRow? _private(DbRow s) {
    final p = s['private'];
    if (p is List) return p.isEmpty ? null : Map<String, dynamic>.from(p.first as Map);
    if (p is Map) return Map<String, dynamic>.from(p);
    return null;
  }

  final DbRow raw;
  final String klass;
  final String? section;
  final String? rollNo;
  final String? stream;
  final String enrolStatus;
  final Fees? fees;
  String? photoSrc; // signed link to the uploaded photo

  String get id => raw['id'] as String;
  String get name => _s(raw['name']) ?? '';
  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final fields = [name, fatherName, motherName, admissionNo, rollNo, text('srn')];
    if (fields.any((v) => v?.toLowerCase().contains(q) ?? false)) return true;
    if (!RegExp(r'^[+\d ()-]+$').hasMatch(q)) return false;
    final digits = q.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return false;
    return [parentPhone, fatherPhone, motherPhone, admissionNo].any((v) => v?.replaceAll(RegExp(r'\D'), '').contains(digits) ?? false);
  }

  String? get admissionNo => _s(raw['admission_no']);
  String? get gender => _s(raw['gender']);
  String? get dob => _s(raw['dob']);
  String? get fatherName => _s(raw['father_name']);
  String? get motherName => _s(raw['mother_name']);
  String? get admissionDate => _s(raw['admission_date']);
  String? get photoPath => _s(raw['photo_path']);
  String? get photoUrl => _s(raw['photo_url']);
  String? get fatherPhone => _s(raw['father_phone']);
  String? get motherPhone => _s(raw['mother_phone']);
  String? get parentPhone => _s(raw['parent_phone']) ?? fatherPhone ?? motherPhone;
  String? get address => [_s(raw['address']), _s(raw['city'])].whereType<String>().join(', ').let((v) => v.isEmpty ? null : v);
  String? get pickupPoint => _s(raw['pickup_point']);
  String? get busStopId => _s(raw['bus_stop_id']);
  bool get usesBus => raw['uses_bus'] == true;
  // Any column as text, for the edit form.
  String text(String column) => _s(raw[column]) ?? '';
  // F and M as the web saves them; older imports spell it out.
  String? get genderText => switch (gender?.toLowerCase()) {
    null => null,
    'f' || 'female' || 'girl' => 'Girl',
    'm' || 'male' || 'boy' => 'Boy',
    final g => g[0].toUpperCase() + g.substring(1),
  };
  // The session's status wins, as on the web (active, inactive or left).
  String get status => enrolStatus;
  bool get active => status == 'active';

  // The photo to show: the uploaded one, else one hosted elsewhere.
  String? get photo => photoSrc ?? (photoUrl != null && RegExp(r'^https?://', caseSensitive: false).hasMatch(photoUrl!) ? photoUrl : null);
}

extension Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

// One fee due (a fee_invoice_balances row) with its fee's name.
class Due {
  Due(this.raw, this.headName);
  final DbRow raw;
  final String headName;

  String get id => raw['id'] as String;
  String get sessionId => '${raw['session_id']}';
  String get period => '${raw['period'] ?? ''}';
  String get label => '${raw['label'] ?? ''}';
  String? get dueDate => _s(raw['due_date']);
  num get amount => _n(raw['amount']);
  num get concession => _n(raw['concession']);
  num get paid => _n(raw['paid']);
  num get balance => _n(raw['balance']);
  bool get open => balance > 0;

  // Due by today (or with no date).
  bool isNow(String today) => dueDate == null || dueDate!.compareTo(today) <= 0;
  // From before this session: the old system's balances, or last year.
  bool isEarlier(String sessionId) => period == 'opening' || this.sessionId != sessionId;

  // The order record_payment() pays dues in: oldest due date first.
  static int payOrder(Due a, Due b) {
    final d = (a.dueDate ?? '').compareTo(b.dueDate ?? '');
    return d != 0 ? d : '${a.raw['created_at'] ?? ''}'.compareTo('${b.raw['created_at'] ?? ''}');
  }
}

class Payment {
  Payment(this.raw);
  final DbRow raw;
  String get id => raw['id'] as String;
  num get amount => _n(raw['amount']);
  String get method => '${raw['method'] ?? ''}';
  String? get reference => _s(raw['reference']);
  String get paidOn => '${raw['paid_on'] ?? ''}';
  String get receiptNo => '${raw['receipt_no'] ?? ''}';
  String get status => '${raw['status'] ?? 'success'}';
  String? get collectedBy => _s(raw['collected_by']) ?? _s(raw['received_by']);
}

const payMethods = {'cash': 'Cash', 'upi': 'UPI', 'cheque': 'Cheque', 'card': 'Card', 'bank_transfer': 'Bank transfer'};
const methodLabel = {...payMethods, 'netbanking': 'Net banking', 'online': 'Online'};

class Notice {
  Notice(this.raw);
  final DbRow raw;
  String get id => raw['id'] as String;
  String get title => '${raw['title'] ?? ''}';
  String get body => '${raw['body'] ?? ''}';
  bool get forParents => raw['for_parents'] != false;
  bool get pinned => raw['pinned'] == true;
  String get createdBy => '${raw['created_by'] ?? ''}';
  String? get authorName => _s(raw['author_name']);
  String get createdAt => '${raw['created_at'] ?? ''}';
  String? get eventOn => _s(raw['event_on']);
  String? get imagePath => _s(raw['image_path']);
  String? get category => _s(raw['category']);
  bool get letterhead => raw['letterhead'] == true;
  String? get signedBy => _s(raw['signed_by']);

  // A picture shows for 30 days after posting, then goes.
  bool get showsImage {
    final at = DateTime.tryParse(createdAt);
    return imagePath != null && at != null && DateTime.now().difference(at).inDays < 30;
  }
}

// A notice can be tagged as a win, for the homepage (as on the web).
const noticeCategories = {'sports': 'Sports', 'academic': 'Academic', 'cultural': 'Cultural', 'environment': 'Environment', 'other': 'Other'};
