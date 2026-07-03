/// BLE Command Transmitter (internal)
///
/// Handles BLE command encoding, short protocol compression,
/// chunked transmission, command retry, and response parsing.
library command_transmitter;

/// Internal command transmitter interface.
abstract class CommandTransmitter {
  /// Send a command and wait for the response.
  ///
  /// Automatically applies short protocol encoding when needed.
  /// Retries on failure up to [maxRetries] times.
  Future<Map<String, dynamic>?> sendCommand(
    Map<String, dynamic> command, {
    int maxRetries = 2,
    bool useShortProtocol = true,
    bool withoutResponse = false,
  });

  /// Raw message stream (decoded from short protocol).
  Stream<Map<String, dynamic>> get onMessage;

  /// Maximum Transmission Unit for the current connection.
  int get mtu;

  /// Whether currently sending a chunked message.
  bool get isSendingChunked;

  /// Release resources.
  void dispose();
}
