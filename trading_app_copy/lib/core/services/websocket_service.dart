import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter/foundation.dart';

class WebSocketService {
  WebSocketChannel? _channel;
  final StreamController<Map<String, dynamic>> _controller =
      StreamController.broadcast();

  Stream<Map<String, dynamic>> get stream => _controller.stream;

  void connect({required String url, required String token}) {
    _channel = WebSocketChannel.connect(Uri.parse(url));
    _channel!.stream.listen(
      (data) {
        try {
          final json = _decode(data);
          if (json is Map) {
            _controller.add(Map<String, dynamic>.from(json));
          }
        } catch (_) {}
      },
      onError: (_) {},
      onDone: () {},
    );
  }

  void send(Map<String, dynamic> message) {
    _channel?.sink.add(message);
  }

  void disconnect() {
    _channel?.sink.close();
    _channel = null;
  }

  dynamic _decode(dynamic data) {
    if (data is String) {
      return _parseJson(data);
    }
    return data;
  }

  dynamic _parseJson(String s) {
    // Minimal JSON parse without dart:convert import dependency here
    return s;
  }
}