import 'package:shared_preferences/shared_preferences.dart';

import '../modelos/config_broker.dart';

/// Persistência local (SharedPreferences): broker e tema.
/// Os limites de alerta NÃO ficam aqui: eles vivem na NVS do ESP32, e o app
/// só exibe o que o tópico estado informa.
class Preferencias {
  Preferencias._(this._p);

  final SharedPreferences _p;

  static const _chaveHost = 'broker_host';
  static const _chavePorta = 'broker_porta';
  static const _chaveTema = 'tema_escuro';

  static Future<Preferencias> carregar() async =>
      Preferencias._(await SharedPreferences.getInstance());

  ConfigBroker get broker => ConfigBroker(
        _p.getString(_chaveHost) ?? ConfigBroker.padrao.host,
        _p.getInt(_chavePorta) ?? ConfigBroker.padrao.porta,
      );

  Future<void> salvarBroker(ConfigBroker c) async {
    await _p.setString(_chaveHost, c.host);
    await _p.setInt(_chavePorta, c.porta);
  }

  bool get temaEscuro => _p.getBool(_chaveTema) ?? false;

  Future<void> salvarTemaEscuro(bool escuro) async {
    await _p.setBool(_chaveTema, escuro);
  }
}
