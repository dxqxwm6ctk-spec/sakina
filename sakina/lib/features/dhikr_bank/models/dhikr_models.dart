// Domain models for the Local-First Dhikr Bank (بنك الذكر والاستغفار).
// Designed modularly with sync-ready IDs and timestamps for future cloud sync.

enum DhikrSource {
  tasbeeh('tasbeeh', 'مسبحة'),
  manual('manual', 'يدوي');

  const DhikrSource(this.code, this.arabicLabel);
  final String code;
  final String arabicLabel;

  static DhikrSource fromCode(String code) =>
      values.firstWhere((e) => e.code == code, orElse: () => DhikrSource.manual);
}

enum DhikrCategory {
  istighfar('istighfar', 'الاستغفار'),
  tasbeeh('tasbeeh', 'التسبيح'),
  tahmid('tahmid', 'الحمد'),
  takbir('takbir', 'التكبير'),
  tahlil('tahlil', 'التهليل'),
  salawat('salawat', 'الصلاة على النبي'),
  custom('custom', 'ذكر مخصص');

  const DhikrCategory(this.code, this.arabicLabel);
  final String code;
  final String arabicLabel;

  static DhikrCategory fromCode(String code) =>
      values.firstWhere((e) => e.code == code, orElse: () => DhikrCategory.custom);
}

String dhikrDayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String dhikrMonthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

String dhikrYearKey(DateTime d) => d.year.toString().padLeft(4, '0');

class DhikrType {
  const DhikrType({
    required this.id,
    required this.name,
    required this.text,
    required this.category,
    required this.isCustom,
    this.isArchived = false,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String text;
  final DhikrCategory category;
  final bool isCustom;
  final bool isArchived;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  DhikrType copyWith({
    String? name,
    String? text,
    DhikrCategory? category,
    bool? isArchived,
    int? sortOrder,
    DateTime? updatedAt,
  }) =>
      DhikrType(
        id: id,
        name: name ?? this.name,
        text: text ?? this.text,
        category: category ?? this.category,
        isCustom: isCustom,
        isArchived: isArchived ?? this.isArchived,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'text': text,
        'category': category.code,
        'is_custom': isCustom ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'sort_order': sortOrder,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory DhikrType.fromMap(Map<String, Object?> map) => DhikrType(
        id: map['id'] as String,
        name: map['name'] as String,
        text: map['text'] as String,
        category: DhikrCategory.fromCode(map['category'] as String? ?? 'custom'),
        isCustom: (map['is_custom'] as int? ?? 0) == 1,
        isArchived: (map['is_archived'] as int? ?? 0) == 1,
        sortOrder: map['sort_order'] as int? ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );
}

class DhikrEntry {
  const DhikrEntry({
    required this.id,
    required this.dhikrId,
    required this.count,
    required this.source,
    required this.recordedAt,
    required this.dayKey,
    required this.monthKey,
    required this.yearKey,
    this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String dhikrId;
  final int count;
  final DhikrSource source;
  final DateTime recordedAt;
  final String dayKey;
  final String monthKey;
  final String yearKey;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  DhikrEntry copyWith({
    String? dhikrId,
    int? count,
    DhikrSource? source,
    DateTime? recordedAt,
    String? note,
    DateTime? updatedAt,
  }) {
    final rec = recordedAt ?? this.recordedAt;
    return DhikrEntry(
      id: id,
      dhikrId: dhikrId ?? this.dhikrId,
      count: count ?? this.count,
      source: source ?? this.source,
      recordedAt: rec,
      dayKey: dhikrDayKey(rec),
      monthKey: dhikrMonthKey(rec),
      yearKey: dhikrYearKey(rec),
      note: note ?? this.note,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'dhikr_id': dhikrId,
        'count': count,
        'source': source.code,
        'recorded_at': recordedAt.millisecondsSinceEpoch,
        'day_key': dayKey,
        'month_key': monthKey,
        'year_key': yearKey,
        'note': note,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory DhikrEntry.fromMap(Map<String, Object?> map) => DhikrEntry(
        id: map['id'] as String,
        dhikrId: map['dhikr_id'] as String,
        count: map['count'] as int,
        source: DhikrSource.fromCode(map['source'] as String? ?? 'manual'),
        recordedAt: DateTime.fromMillisecondsSinceEpoch(map['recorded_at'] as int),
        dayKey: map['day_key'] as String,
        monthKey: map['month_key'] as String,
        yearKey: map['year_key'] as String,
        note: map['note'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );
}

class DhikrBalance {
  const DhikrBalance({
    required this.dhikrId,
    this.lifetime = 0,
    this.today = 0,
    this.thisMonth = 0,
    this.thisYear = 0,
  });

  final String dhikrId;
  final int lifetime;
  final int today;
  final int thisMonth;
  final int thisYear;
}

class DhikrPeriodStat {
  const DhikrPeriodStat({
    required this.periodKey,
    required this.total,
    required this.byDhikr,
  });

  final String periodKey;
  final int total;
  final Map<String, int> byDhikr;
}

class DhikrBankBackup {
  const DhikrBankBackup({
    this.version = 1,
    required this.exportedAt,
    required this.types,
    required this.entries,
  });

  final int version;
  final DateTime exportedAt;
  final List<DhikrType> types;
  final List<DhikrEntry> entries;

  Map<String, Object?> toJson() => {
        'version': version,
        'exportedAt': exportedAt.millisecondsSinceEpoch,
        'types': [for (final t in types) t.toMap()],
        'entries': [for (final e in entries) e.toMap()],
      };

  factory DhikrBankBackup.fromJson(Map<String, Object?> json) => DhikrBankBackup(
        version: json['version'] as int? ?? 1,
        exportedAt: DateTime.fromMillisecondsSinceEpoch(json['exportedAt'] as int),
        types: [
          for (final t in (json['types'] as List<dynamic>? ?? const []))
            DhikrType.fromMap(Map<String, Object?>.from(t as Map)),
        ],
        entries: [
          for (final e in (json['entries'] as List<dynamic>? ?? const []))
            DhikrEntry.fromMap(Map<String, Object?>.from(e as Map)),
        ],
      );
}
