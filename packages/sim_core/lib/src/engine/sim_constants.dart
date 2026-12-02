/// Exact protocol timer and safety constants aligned with Packet Tracer 9.0.1.
abstract final class SimConstants {
  static const int camAgingMs = 300000;
  static const int arpRetryMs = 2000;
  static const int arpCacheTtlMs = 14400000;
  static const int icmpBaseDelayMs = 1;

  static const int stpHelloMs = 2000;
  static const int stpForwardDelayMs = 15000;
  static const int stpMaxAgeMs = 20000;

  static const int dtpHelloMs = 30000;
  static const int cdpHelloMs = 60000;
  static const int cdpHoldMs = 180000;

  static const int ripUpdateMs = 30000;
  static const int ripTimeoutMs = 180000;
  static const int ripFlushMs = 240000;

  static const int ospfHelloMs = 10000;
  static const int ospfDeadMs = 40000;

  static const int dhcpTimeoutMs = 5000;
  static const int dnsTimeoutMs = 3000;

  static const int iosEchoTimeoutMs = 2000;
  static const int pcEchoTimeoutMs = 4000;

  static const int hostDefaultTtl = 128;
  static const int ciscoDefaultTtl = 255;

  static const int natIcmpTimeoutMs = 60000;
  static const int natUdpTimeoutMs = 300000;
  static const int natTcpTimeoutMs = 86400000;

  static const int maxEventsPerStep = 5000;
  static const int maxHistoryEvents = 1000;
}
