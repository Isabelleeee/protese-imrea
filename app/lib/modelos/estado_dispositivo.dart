/// Uma mensagem do tópico estado.
/// {"online":true,"bat":87,"vbat":4.91,"rssi":-61,"sessao":true,
///  "repouso":false,"temp_max":37.0,"umid_max":80.0}
class EstadoDispositivo {
  const EstadoDispositivo({
    required this.online,
    required this.recebidoEm,
    this.bateriaPct,
    this.vbat,
    this.rssi,
    this.sessao = false,
    this.repouso = false,
    this.tempMax,
    this.umidMax,
  });

  final bool online;
  final DateTime recebidoEm;
  final int? bateriaPct;
  final double? vbat;
  final int? rssi;
  final bool sessao;
  final bool repouso;
  final double? tempMax;
  final double? umidMax;

  /// O last will traz só {"online":false}. Nesse caso os últimos valores
  /// conhecidos (bateria, limites, sessão) são mantidos para exibição.
  static EstadoDispositivo? deJson(
    Map<String, dynamic> j,
    DateTime agora,
    EstadoDispositivo? anterior,
  ) {
    final online = j['online'];
    if (online is! bool) return null;
    if (!online) {
      return EstadoDispositivo(
        online: false,
        recebidoEm: agora,
        bateriaPct: anterior?.bateriaPct,
        vbat: anterior?.vbat,
        sessao: anterior?.sessao ?? false,
        tempMax: anterior?.tempMax,
        umidMax: anterior?.umidMax,
      );
    }
    return EstadoDispositivo(
      online: true,
      recebidoEm: agora,
      bateriaPct: _inteiro(j['bat']),
      vbat: _real(j['vbat']),
      rssi: _inteiro(j['rssi']),
      sessao: j['sessao'] == true,
      repouso: j['repouso'] == true,
      tempMax: _real(j['temp_max']),
      umidMax: _real(j['umid_max']),
    );
  }
}

double? _real(Object? v) => v is num ? v.toDouble() : null;
int? _inteiro(Object? v) => v is num ? v.toInt() : null;
