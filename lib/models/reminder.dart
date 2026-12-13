// models/reminder.dart
class Reminder {
  final int? id;
  final int medicationId;
  final String reminderTime;
  final int isEnabled;

  Reminder({
    this.id,
    required this.medicationId,
    required this.reminderTime,
    this.isEnabled = 1,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'medication_id': medicationId,
      'reminder_time': reminderTime,
      'is_enabled': isEnabled,
    };
  }

  factory Reminder.fromMap(Map<String, dynamic> map) {
    return Reminder(
      id: map['id'] as int?,
      medicationId: map['medication_id'] as int,
      reminderTime: map['reminder_time'] as String,
      isEnabled: map['is_enabled'] as int,
    );
  }
}