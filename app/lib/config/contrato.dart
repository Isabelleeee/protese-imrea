/// Contrato MQTT combinado com o firmware (protese_firmware.ino).
/// Qualquer mudança aqui precisa ser feita também no firmware.
class Contrato {
  Contrato._();

  static const topicoBase = 'imrea/grupoA/protese/';

  /// ESP32 -> app, a cada 5 s, sem retain.
  static const topicoTelemetria = '${topicoBase}telemetria';

  /// ESP32 -> app, com retain. Last will no mesmo tópico: {"online":false}.
  static const topicoEstado = '${topicoBase}estado';

  /// App -> ESP32. Sem retain: um "iniciar" retido seria reaplicado a cada
  /// reconexão do ESP32 e zeraria a contagem.
  static const topicoCmd = '${topicoBase}cmd';

  /// Faixas aceitas pelo firmware. Valores fora delas são ignorados pelo
  /// ESP32, então o app valida antes de enviar.
  static const double tempMin = 20;
  static const double tempMax = 50;
  static const double umidMin = 20;
  static const double umidMax = 100;

  static const periodoTelemetria = Duration(seconds: 5);

  /// Três períodos sem telemetria com o estado "online" = sem dados recentes.
  static const semDadosApos = Duration(seconds: 15);

  /// Tempo máximo para o tópico estado confirmar um comando.
  static const timeoutComando = Duration(seconds: 10);

  /// Histórico mantido em memória: 1 h a 5 s por amostra.
  static const maxAmostras = 720;

  /// Abaixo disso, "ts" é tempo desde o boot (ESP32 sem NTP), não epoch.
  static const tsEpochMinimo = 1600000000;
}
