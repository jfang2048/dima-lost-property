typedef Json = Map<String, dynamic>;

const categories = {
  'bag': 'Bag',
  'electronics': 'Electronics',
  'clothing': 'Clothing',
  'documents': 'Documents',
  'keys': 'Keys',
  'other': 'Other',
};

const caseStatuses = {
  'open': 'Open',
  'verifying': 'Verifying ownership',
  'ready_for_return': 'Ready for collection',
  'closed': 'Closed',
};

const itemStatuses = {
  'stored': 'Stored',
  'reserved': 'Reserved',
  'returned': 'Returned',
};

enum Role { passenger, staff, operator }

class Session {
  const Session({required this.token, required this.email, required this.role});

  factory Session.fromJson(Json json) {
    final user = json['user'] as Json;
    return Session(
      token: json['token'] as String,
      email: user['email'] as String,
      role: Role.values.byName(user['role'] as String),
    );
  }

  final String token;
  final String email;
  final Role role;
}

class Journey {
  Journey.fromJson(Json json)
    : id = json['id'] as String,
      name = json['name'] as String,
      stations = List.unmodifiable((json['stations'] as List).cast<String>());

  final String id;
  final String name;
  final List<String> stations;
}

class TransitSource {
  TransitSource.fromJson(Json json)
    : status = json['status'] as String,
      serviceEnd = json['service_end'] as String?,
      journeyIds = List.unmodifiable(
        (json['journey_ids'] as List).cast<String>(),
      );

  final String status;
  final String? serviceEnd;
  final List<String> journeyIds;
}

class CaseEvent {
  CaseEvent.fromJson(Json json)
    : event = json['event'] as String,
      occurredAt = DateTime.parse(json['occurred_at'] as String);

  final String event;
  final DateTime occurredAt;
}

class LostReport {
  LostReport.fromJson(Json json)
    : id = json['id'] as String,
      category = json['category'] as String,
      description = json['description'] as String,
      distinguishingDetails = json['private_distinguishing_details'] as String?,
      journeyId = json['journey_id'] as String,
      occurredAt = DateTime.parse(json['occurred_at'] as String),
      status = json['status'] as String,
      collectionInstructions = json['collection_instructions'] as String?,
      passengerEmail = json['passenger_email'] as String?,
      actionableCandidateCount =
          json['actionable_candidate_count'] as int? ?? 0,
      timeline = List.unmodifiable(
        (json['timeline'] as List? ?? const []).map(
          (entry) => CaseEvent.fromJson(entry as Json),
        ),
      );

  final String id;
  final String category;
  final String description;
  final String? distinguishingDetails;
  final String journeyId;
  final DateTime occurredAt;
  final String status;
  final String? collectionInstructions;
  final String? passengerEmail;
  final int actionableCandidateCount;
  final List<CaseEvent> timeline;
}

class LossDraft {
  const LossDraft({
    required this.category,
    required this.description,
    required this.distinguishingDetails,
    required this.journeyId,
    required this.occurredAt,
  });

  factory LossDraft.fromJson(Json json) => LossDraft(
    category: json['category'] as String,
    description: json['description'] as String,
    distinguishingDetails: json['private_distinguishing_details'] as String,
    journeyId: json['journey_id'] as String,
    occurredAt: DateTime.parse(json['occurred_at'] as String),
  );

  final String category;
  final String description;
  final String distinguishingDetails;
  final String journeyId;
  final DateTime occurredAt;

  Json toJson() => {
    'category': category,
    'description': description,
    'private_distinguishing_details': distinguishingDetails,
    'journey_id': journeyId,
    'occurred_at': occurredAt.toUtc().toIso8601String(),
  };
}

class FoundItem {
  FoundItem.fromJson(Json json)
    : id = json['id'] as String,
      category = json['category'] as String,
      description = json['description'] as String,
      journeyId = json['journey_id'] as String,
      foundAt = DateTime.parse(json['found_at'] as String),
      onBoardLocation = json['on_board_location'] as String?,
      storageLocation = json['storage_location'] as String,
      status = json['status'] as String? ?? 'stored';

  final String id;
  final String category;
  final String description;
  final String journeyId;
  final DateTime foundAt;
  final String? onBoardLocation;
  final String storageLocation;
  final String status;
}

class FindDraft {
  const FindDraft({
    required this.category,
    required this.description,
    required this.journeyId,
    required this.foundAt,
    required this.onBoardLocation,
    required this.storageLocation,
  });

  final String category;
  final String description;
  final String journeyId;
  final DateTime foundAt;
  final String onBoardLocation;
  final String storageLocation;

  Map<String, String> toFields() => {
    'category': category,
    'description': description,
    'journey_id': journeyId,
    'found_at': foundAt.toUtc().toIso8601String(),
    if (onBoardLocation.isNotEmpty) 'on_board_location': onBoardLocation,
    'storage_location': storageLocation,
  };
}

class Delivery {
  Delivery.fromJson(Json json)
    : id = json['id'] as String,
      kind = json['kind'] as String,
      status = json['status'] as String,
      attempts = json['attempts'] as int;

  final String id;
  final String kind;
  final String status;
  final int attempts;
}

class Candidate {
  Candidate.fromJson(Json json)
    : id = json['id'] as String,
      score = (json['score'] as num).toDouble(),
      status = json['status'] as String,
      verificationNote = json['verification_note'] as String?,
      item = FoundItem.fromJson(json['item'] as Json),
      deliveries = List.unmodifiable(
        (json['notifications'] as List).map(
          (entry) => Delivery.fromJson(entry as Json),
        ),
      );

  final String id;
  final double score;
  final String status;
  final String? verificationNote;
  final FoundItem item;
  final List<Delivery> deliveries;
}
