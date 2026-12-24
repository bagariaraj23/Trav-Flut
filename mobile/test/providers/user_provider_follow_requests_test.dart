import 'package:flutter_test/flutter_test.dart';
import 'package:tripthread/models/api_response.dart';
import 'package:tripthread/models/follow_status.dart';
import 'package:tripthread/providers/user_provider.dart';
import 'package:tripthread/services/api_service.dart';

class _FollowRequestsApi extends ApiService {
  int calls = 0;
  bool failFirst = true;

  @override
  Future<ApiResponse<List<FollowRequestDto>>> getPendingFollowRequests() async {
    calls++;
    if (failFirst && calls == 1) {
      return const ApiResponse(
        success: false,
        error: 'Network error occurred',
      );
    }
    return ApiResponse(
      success: true,
      data: [
        FollowRequestDto(
          id: 'req-1',
          followerId: 'user-2',
          followeeId: 'user-1',
          status: 'PENDING',
          createdAt: DateTime.parse('2026-12-21T11:00:00.000Z'),
          follower: UserFollowDto(
            id: 'user-2',
            username: 'traveler',
            name: 'Traveler',
            isPrivate: false,
            createdAt: DateTime.parse('2026-01-01T00:00:00.000Z'),
            updatedAt: DateTime.parse('2026-01-01T00:00:00.000Z'),
          ),
        ),
      ],
    );
  }
}

void main() {
  test('a later successful load clears a previous follow-request network error',
      () async {
    final api = _FollowRequestsApi();
    final provider = UserProvider(apiService: api);

    await provider.loadPendingFollowRequests();
    expect(provider.followRequestsError, 'Network error occurred');
    expect(provider.pendingFollowRequests, isEmpty);

    await provider.loadPendingFollowRequests();
    expect(provider.followRequestsError, isNull);
    expect(provider.pendingFollowRequests, hasLength(1));
    expect(provider.pendingFollowRequests.first.follower.username, 'traveler');
  });
}
