/// Endereço do broker MQTT. Tem que ser o mesmo MQTT_HOST/MQTT_PORT do firmware.
class ConfigBroker {
  const ConfigBroker(this.host, this.porta);

  final String host;
  final int porta;

  static const padrao = ConfigBroker('test.mosquitto.org', 1883);

  @override
  String toString() => '$host:$porta';
}
