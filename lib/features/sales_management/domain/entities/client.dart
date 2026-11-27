/// Entité Client du domaine.
enum ClientNote {
  satisfaisant("Satisfaisant"),
  passable("Passable"),
  insuffisant("Insuffisant");

  final String label;
  const ClientNote(this.label);

  static ClientNote fromString(String? value) {
    if (value == null || value.trim().isEmpty) return ClientNote.satisfaisant;
    return ClientNote.values.firstWhere(
      (e) => e.label.toLowerCase() == value.trim().toLowerCase(),
      orElse: () => ClientNote.satisfaisant,
    );
  }
}

enum ClientStatus {
  actif("Actif"),
  inactif("Inactif");

  final String label;
  const ClientStatus(this.label);

  static ClientStatus fromString(String? value) {
    if (value == null || value.trim().isEmpty) return ClientStatus.actif;
    return ClientStatus.values.firstWhere(
      (e) => e.label.toLowerCase() == value.trim().toLowerCase(),
      orElse: () => ClientStatus.actif,
    );
  }
}

class Client {
  final String id;
  final String name;
  final String? phone;
  final String? address;
  final ClientNote note;
  final ClientStatus status;

  const Client({
    required this.id,
    required this.name,
    this.phone,
    this.address,
    this.note = ClientNote.satisfaisant,
    this.status = ClientStatus.actif,
  });

  Client copyWith({
    String? id,
    String? name,
    String? phone,
    String? address,
    ClientNote? note,
    ClientStatus? status,
  }) {
    return Client(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      note: note ?? this.note,
      status: status ?? this.status,
    );
  }

  @override
  String toString() =>
      "Client(id: $id, name: $name, note: ${note.label}, status: ${status.label})";
}
