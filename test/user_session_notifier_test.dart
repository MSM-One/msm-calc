import 'package:flutter_test/flutter_test.dart';
import 'package:msm_calc/models/user_session_notifier.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeRealtimeChannel extends Fake implements RealtimeChannel {}

void main() {
  group('UserSessionNotifier Realtime Subscription Deduplication Tests', () {
    setUp(() {
      UserSessionNotifier.resetRealtimeForTest();
    });

    tearDown(() {
      UserSessionNotifier.resetRealtimeForTest();
    });

    test(
        'subscribes once per user session, skips duplicate calls, and cleanly awaits channel replacement on user change',
        () async {
      final List<String> createdTopics = [];
      final List<RealtimeChannel> createdChannels = [];
      int removeCount = 0;

      UserSessionNotifier.testChannelBuilder =
          (filterColumn, filterValue, onUpdate, onStatus) {
        final channel = _FakeRealtimeChannel();
        createdTopics.add('$filterColumn:$filterValue');
        createdChannels.add(channel);
        onStatus(RealtimeSubscribeStatus.subscribed, null);
        return channel;
      };
      UserSessionNotifier.testChannelRemover = (channel) async {
        removeCount++;
      };

      // Duplicate/concurrent calls for the same user should subscribe only once
      await Future.wait([
        UserSessionNotifier.subscribeToUserUpdates('user-123'),
        UserSessionNotifier.subscribeToUserUpdates('user-123'),
        UserSessionNotifier.subscribeToUserUpdates(' user-123 '),
      ]);

      expect(createdTopics, ['id:user-123']);
      expect(removeCount, 0);

      // Subsequent call after already subscribed for same user is a no-op
      await UserSessionNotifier.subscribeToUserUpdates('user-123');
      expect(createdTopics, ['id:user-123']);
      expect(removeCount, 0);

      // Switching to a different user awaits removing the previous channel first
      await UserSessionNotifier.subscribeToUserUpdates('Admin@MSM.com');
      expect(removeCount, 1);
      expect(createdTopics, ['id:user-123', 'email:admin@msm.com']);

      // Explicit unsubscribe removes channel and permits future re-subscribe
      await UserSessionNotifier.unsubscribeUserUpdates();
      expect(removeCount, 2);

      await UserSessionNotifier.subscribeToUserUpdates('Admin@MSM.com');
      expect(createdTopics.length, 3);
    });
  });
}
