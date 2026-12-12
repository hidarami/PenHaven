import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// ─────────────────────────────────────────────────────────────────────────────
// NOTIFICATION SERVICE
// Shows local notifications for community activity (appreciations, replies).
//
// Cadmus is private first, so nothing here runs until the writer publishes
// for the first time: the permission prompt is requested at that moment
// (see CommunityState.publishEntry), never at app launch.
//
// Delivery from the server (push) is a separate step; this service is the
// on-device half that turns an incoming event into a notification.
// ─────────────────────────────────────────────────────────────────────────────

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channelId = 'cadmus_community';
  static const _channelName = 'Community';
  static const _channelDesc = 'Appreciations and replies to your writing';

  static const _androidChannel = AndroidNotificationChannel(
    _channelId,
    _channelName,
    description: _channelDesc,
    importance: Importance.defaultImportance,
  );

  Future<void> init() async {
    if (_initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      await _plugin.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
      );

      if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.createNotificationChannel(_androidChannel);
      }

      _initialized = true;
    } catch (e) {
      debugPrint('[NotificationService] init failed: $e');
    }
  }

  /// Asks the OS for permission to show notifications. Call this at a moment
  /// the writer would expect it (for example right after they publish), not
  /// at launch.
  Future<bool> requestPermission() async {
    if (!_initialized) await init();
    try {
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
                alert: true, badge: true, sound: true) ??
            false;
      }
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? false;
      }
    } catch (e) {
      debugPrint('[NotificationService] requestPermission: $e');
    }
    return false;
  }

  NotificationDetails get _details => const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: false,
        ),
      );

  /// Shows one community notification. [id] lets a later event for the same
  /// piece replace the earlier one instead of stacking.
  Future<void> showCommunity({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_initialized) await init();
    try {
      await _plugin.show(id, title, body, _details);
    } catch (e) {
      debugPrint('[NotificationService] showCommunity: $e');
    }
  }

  Future<void> cancelAll() async => _plugin.cancelAll();
}
