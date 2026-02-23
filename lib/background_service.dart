import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

final FlutterLocalNotificationsPlugin notifications =
    FlutterLocalNotificationsPlugin();

Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
    ),
    iosConfiguration: IosConfiguration(),
  );

  service.startService();
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidInit);
  await notifications.initialize(initSettings);

  final client = MqttServerClient(
    'broker.hivemq.com',
    'shop_42_${DateTime.now()}',
  );
  client.port = 1883;
  client.keepAlivePeriod = 20;

  await client.connect();
  client.subscribe("shop/42/incoming", MqttQos.atLeastOnce);

  client.updates!.listen((events) {
    final recMess = events[0].payload as MqttPublishMessage;
    final msg = MqttPublishPayload.bytesToStringAsString(
      recMess.payload.message,
    );

    final data = jsonDecode(msg);
    handleOrder(client, data);
  });
}

void handleOrder(MqttServerClient client, Map<String, dynamic> order) {
  showNotification("New Order", "Order ${order['orderId']} received");

  Timer(const Duration(seconds: 30), () {
    sendResponse(client, order['orderId'], "timeout");
  });
}

void sendResponse(MqttServerClient client, String orderId, String status) {
  final builder = MqttClientPayloadBuilder();
  builder.addString(jsonEncode({"orderId": orderId, "status": status}));

  client.publishMessage(
    "shop/42/response",
    MqttQos.atLeastOnce,
    builder.payload!,
  );
}

Future<void> showNotification(String title, String body) async {
  const android = AndroidNotificationDetails(
    'orders',
    'Orders',
    importance: Importance.max,
    priority: Priority.high,
  );

  await notifications.show(
    0,
    title,
    body,
    const NotificationDetails(android: android),
  );
}
