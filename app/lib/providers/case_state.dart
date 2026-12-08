import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../models/records.dart';
import '../repositories/cases_api.dart';
import '../repositories/local_preferences.dart';
import '../repositories/photos.dart';

final apiClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final apiProvider = Provider<CasesApi>((ref) {
  const baseUrl = String.fromEnvironment('API_BASE_URL');
  final uri = Uri.parse(
    baseUrl.isNotEmpty
        ? baseUrl
        : (kIsWeb ? Uri.base.origin : 'http://10.0.2.2:8000'),
  );
  if (uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.scheme != 'https' && (!kDebugMode || uri.scheme != 'http'))) {
    throw const ApiException(
      'Set API_BASE_URL to an HTTPS server URL. Local HTTP is available in debug builds.',
    );
  }
  return CasesApi(
    ref.watch(apiClientProvider),
    uri,
    onUnauthorized: (token) {
      if (ref.mounted) {
        ref.read(sessionProvider.notifier).expireIfCurrent(token);
      }
    },
  );
});

final preferencesRepositoryProvider = Provider(
  (ref) => const LocalPreferences(),
);
final photoRepositoryProvider = Provider(
  (ref) => PhotoRepository(ImagePicker()),
);

final sessionProvider = AsyncNotifierProvider<SessionState, Session?>(
  SessionState.new,
);

class SessionState extends AsyncNotifier<Session?> {
  @override
  Session? build() => null;

  Future<void> signIn(String email, String password) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(apiProvider).login(email, password),
    );
  }

  Future<void> signOut() async {
    if (state.isLoading) return;
    final token = state.value?.token;
    state = const AsyncData(null);
    if (token == null) return;
    try {
      await ref.read(apiProvider).logout(token);
    } on ApiException {
      // Local logout succeeds even when remote revocation is unavailable.
    }
  }

  void expireIfCurrent(String token) {
    if (state.value?.token != token) return;
    state = const AsyncData(null);
    state = AsyncError(
      const ApiException(
        'Your session expired. Sign in again.',
        statusCode: 401,
      ),
      StackTrace.current,
    );
  }
}

String _token(Ref ref) {
  final token = ref.watch(
    sessionProvider.select((session) => session.value?.token),
  );
  if (token == null) throw const ApiException('Sign in to continue.');
  return token;
}

String _currentToken(Ref ref) {
  final token = ref.read(sessionProvider).value?.token;
  if (token == null) throw const ApiException('Sign in to continue.');
  return token;
}

final journeysProvider = FutureProvider.autoDispose<List<Journey>>(
  (ref) => ref.watch(apiProvider).journeys(_token(ref)),
  retry: (_, _) => null,
);

final transitSourceProvider = FutureProvider.autoDispose<TransitSource>(
  (ref) => ref.watch(apiProvider).transitSource(_token(ref)),
  retry: (_, _) => null,
);

final storageLocationsProvider = FutureProvider.autoDispose<List<String>>(
  (ref) => ref.watch(apiProvider).storageLocations(_token(ref)),
  retry: (_, _) => null,
);

final reportsProvider = AsyncNotifierProvider.autoDispose
    .family<ReportList, List<LostReport>, (String, String)>(
      ReportList.new,
      retry: (_, _) => null,
    );

class ReportList extends AsyncNotifier<List<LostReport>> {
  ReportList(this.search);
  final (String, String) search;

  @override
  Future<List<LostReport>> build() => ref
      .watch(apiProvider)
      .reports(_token(ref), query: search.$1, status: search.$2);
}

final inventoryProvider = AsyncNotifierProvider.autoDispose
    .family<ItemList, List<FoundItem>, (String, String)>(
      ItemList.new,
      retry: (_, _) => null,
    );

class ItemList extends AsyncNotifier<List<FoundItem>> {
  ItemList(this.search);
  final (String, String) search;

  @override
  Future<List<FoundItem>> build() => ref
      .watch(apiProvider)
      .items(_token(ref), query: search.$1, category: search.$2);
}

final reportProvider = FutureProvider.autoDispose.family<LostReport, String>(
  (ref, id) => ref.watch(apiProvider).report(_token(ref), id),
  retry: (_, _) => null,
);

final itemProvider = FutureProvider.autoDispose.family<FoundItem, String>(
  (ref, id) => ref.watch(apiProvider).item(_token(ref), id),
  retry: (_, _) => null,
);

final itemPhotoProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, id) => ref.watch(apiProvider).photo(_token(ref), id),
  retry: (_, _) => null,
);

final candidatesProvider = AsyncNotifierProvider.autoDispose
    .family<CandidateList, List<Candidate>, String>(
      CandidateList.new,
      retry: (_, _) => null,
    );

class CandidateList extends AsyncNotifier<List<Candidate>> {
  CandidateList(this.reportId);
  final String reportId;

  @override
  Future<List<Candidate>> build() =>
      ref.watch(apiProvider).candidates(_token(ref), reportId);
}

final actionsProvider = AsyncNotifierProvider.autoDispose<CaseActions, void>(
  CaseActions.new,
);

class CaseActions extends AsyncNotifier<void> {
  @override
  void build() =>
      ref.watch(sessionProvider.select((value) => value.value?.token));

  Future<bool> _run(Future<void> Function() task) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(task);
    if (ref.mounted) state = result;
    return !result.hasError;
  }

  Future<bool> reportLoss(LossDraft draft) => _run(() async {
    await ref.read(apiProvider).addReport(_currentToken(ref), draft);
    if (ref.mounted) ref.invalidate(reportsProvider);
  });

  Future<bool> recordFind(FindDraft draft, Uint8List photo) => _run(() async {
    await ref.read(apiProvider).addItem(_currentToken(ref), draft, photo);
    if (ref.mounted) ref.invalidate(inventoryProvider);
  });
}

final caseActionsProvider = AsyncNotifierProvider.autoDispose
    .family<CaseReportActions, void, String>(CaseReportActions.new);

class CaseReportActions extends AsyncNotifier<void> {
  CaseReportActions(this.reportId);
  final String reportId;

  @override
  void build() =>
      ref.watch(sessionProvider.select((value) => value.value?.token));

  Future<bool> _run(Future<void> Function() task) async {
    if (state.isLoading) return false;
    final link = ref.keepAlive();
    try {
      state = const AsyncLoading();
      final result = await AsyncValue.guard(task);
      if (ref.mounted) state = result;
      return !result.hasError;
    } finally {
      link.close();
    }
  }

  Future<bool> correctReport(Json correction) => _run(() async {
    await ref
        .read(apiProvider)
        .correctReport(_currentToken(ref), reportId, correction);
    if (!ref.mounted) return;
    ref.invalidate(reportProvider(reportId));
    ref.invalidate(reportsProvider);
  });

  Future<bool> addCandidate(String itemId) => _run(() async {
    await ref
        .read(apiProvider)
        .addCandidate(_currentToken(ref), reportId, itemId);
    if (!ref.mounted) return;
    ref.invalidate(candidatesProvider(reportId));
    ref.invalidate(reportsProvider);
  });

  Future<bool> act(String candidateId, Json body) => _run(() async {
    await ref
        .read(apiProvider)
        .candidateAction(_currentToken(ref), candidateId, body);
    if (!ref.mounted) return;
    ref.invalidate(candidatesProvider(reportId));
    ref.invalidate(reportProvider(reportId));
    ref.invalidate(reportsProvider);
    ref.invalidate(inventoryProvider);
    ref.invalidate(itemProvider);
  });
}

final photoSelectionProvider =
    AsyncNotifierProvider.autoDispose<PhotoSelection, Uint8List?>(
      PhotoSelection.new,
    );

class PhotoSelection extends AsyncNotifier<Uint8List?> {
  Uint8List? _previous;

  @override
  Uint8List? build() => null;

  Future<void> choose(ImageSource source) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref.read(photoRepositoryProvider).choose(source),
    );
    if (!ref.mounted) return;
    if (result.hasError) {
      state = result;
      return;
    }
    _previous = result.value ?? _previous;
    state = AsyncData(_previous);
  }
}

final inventoryCategoryProvider =
    AsyncNotifierProvider<InventoryCategory, String>(InventoryCategory.new);

class InventoryCategory extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final category = await ref
        .watch(preferencesRepositoryProvider)
        .readInventoryCategory();
    return categories.containsKey(category) ? category : '';
  }

  Future<void> setCategory(String category) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(preferencesRepositoryProvider)
          .saveInventoryCategory(category);
      return category;
    });
  }
}
