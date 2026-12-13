// models/medication.dart

class Medication {
  final int? id;
  final String name;
  final String dosage;
  final String frequency;
  final String startDate;
  final String endDate;
  final List<String> times;
  final bool active;

  Medication({
    this.id,
    required this.name,
    required this.dosage,
    required this.frequency,
    required this.startDate,
    required this.endDate,
    this.times = const [],
    this.active = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'frequency': frequency,
      'start_date': startDate,
      'end_date': endDate,
      'active': active ? 1 : 0,
    };
  }

  factory Medication.fromMap(
    Map<String, dynamic> map, {
    List<String> times = const [],
  }) {
    return Medication(
      id: map['id'] as int?,
      name: map['name'] as String,
      dosage: map['dosage'] as String,
      frequency: map['frequency'] as String,
      startDate: map['start_date'] as String,
      endDate: map['end_date'] as String,
      times: times,
      active: map['active'] == 1,
    );
  }
}
