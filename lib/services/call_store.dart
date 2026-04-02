// ─────────────────────────────────────────
// CALL STORE — in-memory private call logs
// ─────────────────────────────────────────

class CallLog {
  final String id;
  final String name;
  final String? phoneNumber;
  final DateTime timestamp;
  final String type; // 'incoming' or 'outgoing'
  final bool missed;

  CallLog({
    required this.id,
    required this.name,
    this.phoneNumber,
    required this.timestamp,
    required this.type,
    required this.missed,
  });
}

class CallStore {
  static final CallStore _instance = CallStore._internal();
  factory CallStore() => _instance;
  CallStore._internal();

  final List<CallLog> logs = [];

  void addLog({
    required String name,
    String? phoneNumber,
    required String type,
    required bool missed,
  }) {
    logs.insert(
      0,
      CallLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        phoneNumber: phoneNumber,
        timestamp: DateTime.now(),
        type: type,
        missed: missed,
      ),
    );
  }

  void clearLogs() {
    logs.clear();
  }
}