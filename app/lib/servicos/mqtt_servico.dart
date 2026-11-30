import 'dart:async';
import 'dart:convert';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../config/contrato.dart';
import '../modelos/config_broker.dart';

enum ConexaoApp { desconectada, conectando, conectada }

/// Encapsula o cliente MQTT. Não guarda estado de tela: entrega cada
/// mensagem por callback e quem decide o que fazer é a ShellTela.
///
/// Reconexão:
///  - primeira conexão falhou -> nova tentativa a cada 5 s (_retentativa);
///  - conexão caiu depois de estabelecida -> autoReconnect da biblioteca,
///    que também refaz as assinaturas.
///
/// Usa MqttServerClient (TCP), o mesmo transporte do ESP32. Funciona em
/// Android e iOS; não funciona no Flutter Web.
class MqttServico {
  MqttServico({required this.aoReceber, required this.aoMudarConexao});

  final void Function(String topico, String payload) aoReceber;
  final void Function(ConexaoApp conexao) aoMudarConexao;

  MqttServerClient? _cliente;
  StreamSubscription<dynamic>? _assinatura;
  Timer? _retentativa;
  ConfigBroker? _config;
  bool _ativo = false;

  bool get conectado =>
      _cliente?.connectionStatus?.state == MqttConnectionState.connected;

  Future<void> conectar(ConfigBroker config) async {
    encerrar();
    _config = config;
    _ativo = true;
    await _tentar();
  }

  Future<void> _tentar() async {
    final config = _config;
    if (!_ativo || config == null) return;

    final id = 'app-protese-${DateTime.now().millisecondsSinceEpoch % 1000000}';
    final c = MqttServerClient.withPort(config.host, id, config.porta);
    c.logging(on: false);
    c.keepAlivePeriod = 20;
    c.connectTimeoutPeriod = 5000;
    c.autoReconnect = true;
    c.resubscribeOnAutoReconnect = true;
    c.onAutoReconnect = () => aoMudarConexao(ConexaoApp.conectando);
    c.onAutoReconnected = () => aoMudarConexao(ConexaoApp.conectada);
    c.connectionMessage =
        MqttConnectMessage().withClientIdentifier(id).startClean();
    _cliente = c;

    aoMudarConexao(ConexaoApp.conectando);
    try {
      await c.connect();
    } catch (_) {
      c.disconnect();
    }

    // encerrar() ou outro conectar() foi chamado durante a tentativa.
    if (!_ativo || !identical(c, _cliente)) return;

    if (c.connectionStatus?.state != MqttConnectionState.connected) {
      aoMudarConexao(ConexaoApp.desconectada);
      _retentativa = Timer(const Duration(seconds: 5), _tentar);
      return;
    }

    c.subscribe(Contrato.topicoTelemetria, MqttQos.atMostOnce);
    c.subscribe(Contrato.topicoEstado, MqttQos.atLeastOnce);
    _assinatura = c.updates?.listen((mensagens) {
      for (final m in mensagens) {
        final pub = m.payload;
        if (pub is! MqttPublishMessage) continue;
        aoReceber(
          m.topic,
          MqttPublishPayload.bytesToStringAsString(pub.payload.message),
        );
      }
    });
    aoMudarConexao(ConexaoApp.conectada);
  }

  /// Publica em cmd com QoS 1. Retorna false se o app não estiver conectado.
  bool publicarComando(Map<String, Object> campos) {
    final c = _cliente;
    if (c == null || !conectado) return false;
    final builder = MqttClientPayloadBuilder()..addString(jsonEncode(campos));
    c.publishMessage(Contrato.topicoCmd, MqttQos.atLeastOnce, builder.payload!);
    return true;
  }

  void encerrar() {
    _ativo = false;
    _retentativa?.cancel();
    _retentativa = null;
    _assinatura?.cancel();
    _assinatura = null;
    final c = _cliente;
    _cliente = null;
    if (c != null) {
      c.autoReconnect = false;
      c.disconnect();
    }
  }
}
