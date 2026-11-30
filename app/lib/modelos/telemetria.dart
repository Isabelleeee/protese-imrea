import '../config/contrato.dart';

/// Uma mensagem do tópico telemetria.
/// {"ts":1763400000,"passadas":42,"cad":96,"temp":31.5,"umid":72.0,"alerta":"ok"}
class Telemetria {
  const Telemetria({
    required this.ts,
    required this.passadas,
    required this.cadencia,
    required this.temp,
    required this.umid,
    required this.alerta,
    required this.recebidaEm,
  });

  /// Epoch UTC (s) se o ESP32 sincronizou o NTP; senão, segundos desde o boot.
  final int ts;

  /// Ciclos da perna instrumentada desde o início da sessão.
  final int passadas;

  /// Cadência estimada em passos/min (2 x passadas/min, assume marcha simétrica).
  final int cadencia;

  /// null quando a leitura do DHT11 falhou.
  final double? temp;
  final double? umid;

  /// "ok" | "temp" | "umid"
  final String alerta;

  /// Horário de chegada no celular.
  final DateTime recebidaEm;

  bool get tsEhEpoch => ts >= Contrato.tsEpochMinimo;

  /// Horário da amostra. Sem NTP no ESP32, usa o horário de chegada.
  DateTime get instante =>
      tsEhEpoch ? DateTime.fromMillisecondsSinceEpoch(ts * 1000) : recebidaEm;

  /// Identifica amostras reenviadas pelo buffer do ESP32 após reconexão.
  String get chave => '$ts:$passadas';

  bool get emAlerta => alerta == 'temp' || alerta == 'umid';

  /// Retorna null se faltar um campo obrigatório.
  static Telemetria? deJson(Map<String, dynamic> j, DateTime agora) {
    final ts = j['ts'];
    final passadas = j['passadas'];
    if (ts is! num || passadas is! num) return null;
    final alerta = j['alerta'];
    return Telemetria(
      ts: ts.toInt(),
      passadas: passadas.toInt(),
      cadencia: _inteiro(j['cad']) ?? 0,
      temp: _real(j['temp']),
      umid: _real(j['umid']),
      alerta: alerta is String ? alerta : 'ok',
      recebidaEm: agora,
    );
  }
}

double? _real(Object? v) => v is num ? v.toDouble() : null;
int? _inteiro(Object? v) => v is num ? v.toInt() : null;
