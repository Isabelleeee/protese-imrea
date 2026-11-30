import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../config/contrato.dart';
import '../modelos/config_broker.dart';
import '../modelos/estado_dispositivo.dart';
import '../modelos/pendencia.dart';
import '../modelos/status.dart';
import '../modelos/telemetria.dart';
import '../servicos/mqtt_servico.dart';
import '../servicos/preferencias.dart';
import '../util/formatos.dart';
import 'config_tela.dart';
import 'painel_tela.dart';
import 'sessao_tela.dart';
import 'sobre_tela.dart';

/// Rota "/": estrutura do app (AppBar + BottomNavigationBar com 3 abas).
///
/// É o único StatefulWidget que guarda os dados do dispositivo. As abas são
/// StatelessWidget (exceto os sliders da Configuração) e recebem dados por
/// parâmetro e ações por callback. Toda mudança passa por setState aqui.
class ShellTela extends StatefulWidget {
  const ShellTela({
    super.key,
    required this.preferencias,
    required this.aoAlternarTema,
  });

  static const rota = '/';

  final Preferencias preferencias;
  final ValueChanged<bool> aoAlternarTema;

  @override
  State<ShellTela> createState() => _ShellTelaState();
}

class _ShellTelaState extends State<ShellTela> {
  late final MqttServico _mqtt;
  late ConfigBroker _broker;

  ConexaoApp _conexao = ConexaoApp.conectando;
  DateTime? _conectadoEm;

  EstadoDispositivo? _estado;
  Telemetria? _ultima;
  DateTime? _ultimaChegada;

  final List<Telemetria> _historico = [];
  final Set<String> _chaves = {};

  /// Chave = campo do JSON de cmd ("temp_max", "umid_max", "sessao").
  final Map<String, Pendencia> _pendencias = {};

  Timer? _relogio;
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    _broker = widget.preferencias.broker;
    _mqtt = MqttServico(
      aoReceber: _aoReceber,
      aoMudarConexao: _aoMudarConexao,
    );
    // Conecta depois do primeiro frame: os callbacks chamam setState.
    WidgetsBinding.instance.addPostFrameCallback((_) => _mqtt.conectar(_broker));
    // Relógio de 1 s: atualiza "há N s", detecta falta de telemetria e
    // expira comandos sem confirmação.
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) => _verificarPrazos());
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _mqtt.encerrar();
    super.dispose();
  }

  // ---------------------------------------------------------------- entrada

  void _aoMudarConexao(ConexaoApp c) {
    if (!mounted) return;
    setState(() {
      _conexao = c;
      if (c == ConexaoApp.conectada) _conectadoEm = DateTime.now();
    });
  }

  void _aoReceber(String topico, String texto) {
    if (!mounted) return;
    final json = _lerJson(texto);
    if (json == null) return; // payload vazio (retain apagado) ou inválido
    final agora = DateTime.now();
    setState(() {
      if (topico == Contrato.topicoTelemetria) {
        _receberTelemetria(json, agora);
      } else if (topico == Contrato.topicoEstado) {
        _receberEstado(json, agora);
      }
    });
  }

  Map<String, dynamic>? _lerJson(String texto) {
    try {
      final dado = jsonDecode(texto);
      return dado is Map<String, dynamic> ? dado : null;
    } catch (_) {
      return null;
    }
  }

  void _receberTelemetria(Map<String, dynamic> json, DateTime agora) {
    final t = Telemetria.deJson(json, agora);
    if (t == null) return;
    _ultimaChegada = agora;

    // Depois de uma queda de rede o ESP32 reenvia o buffer (até 10 min).
    // Amostra repetida é descartada; amostra atrasada entra na posição certa.
    if (!_chaves.add(t.chave)) return;
    _historico.add(t);
    _historico.sort((a, b) => a.instante.compareTo(b.instante));
    while (_historico.length > Contrato.maxAmostras) {
      _chaves.remove(_historico.removeAt(0).chave);
    }

    // O painel mostra a amostra mais recente, não a última que chegou.
    final u = _ultima;
    if (u == null || !t.instante.isBefore(u.instante)) _ultima = t;
  }

  void _receberEstado(Map<String, dynamic> json, DateTime agora) {
    final e = EstadoDispositivo.deJson(json, agora, _estado);
    if (e == null) return;
    _estado = e;
    if (!e.online) return;

    // O firmware republica o estado depois de cada comando: é a confirmação.
    _pendencias.removeWhere((campo, p) => switch (campo) {
          'temp_max' => _igual(e.tempMax, p.valor),
          'umid_max' => _igual(e.umidMax, p.valor),
          'sessao' => e.sessao == (p.valor == 'iniciar'),
          _ => true,
        });
  }

  bool _igual(double? noDispositivo, Object enviado) =>
      noDispositivo != null &&
      enviado is double &&
      (noDispositivo - enviado).abs() < 0.05;

  void _verificarPrazos() {
    if (!mounted) return;
    final agora = DateTime.now();
    setState(() {
      for (final p in _pendencias.values) {
        if (!p.expirou && agora.difference(p.enviadaEm) > Contrato.timeoutComando) {
          p.expirou = true;
        }
      }
    });
  }

  // ----------------------------------------------------------------- status

  /// Referência para "há quanto tempo não chega telemetria": a última
  /// chegada ou a última (re)conexão do app, o que for mais recente.
  DateTime? get _referenciaDados {
    final chegada = _ultimaChegada;
    final conexao = _conectadoEm;
    if (chegada == null) return conexao;
    if (conexao == null) return chegada;
    return chegada.isAfter(conexao) ? chegada : conexao;
  }

  StatusDispositivo get _status {
    if (_conexao != ConexaoApp.conectada) return StatusDispositivo.appSemBroker;
    final e = _estado;
    if (e == null) return StatusDispositivo.aguardando;
    if (!e.online) return StatusDispositivo.offline;
    if (e.repouso) return StatusDispositivo.repouso;
    final ref = _referenciaDados;
    if (ref == null || DateTime.now().difference(ref) > Contrato.semDadosApos) {
      return StatusDispositivo.semDados;
    }
    return StatusDispositivo.online;
  }

  String _detalhe(StatusDispositivo s) {
    final chegada = _ultimaChegada;
    return switch (s) {
      StatusDispositivo.appSemBroker => _conexao == ConexaoApp.conectando
          ? 'Conectando a $_broker…'
          : 'Sem conexão com $_broker. Nova tentativa em instantes.',
      StatusDispositivo.aguardando =>
        'Conectado ao broker. Nenhuma mensagem do dispositivo ainda.',
      StatusDispositivo.online => chegada == null
          ? 'Aguardando a primeira telemetria.'
          : 'Última telemetria há ${tempoDesde(chegada)}.',
      StatusDispositivo.semDados => chegada == null
          ? 'Nenhuma telemetria desde a conexão do app.'
          : 'Nenhuma telemetria há ${tempoDesde(chegada)}.',
      StatusDispositivo.repouso =>
        'Light sleep por inatividade. Movimente a maquete para acordar.',
      StatusDispositivo.offline =>
        'O ESP32 perdeu a conexão (last will). Se estiver ligado, o alerta '
            'local continua funcionando.',
    };
  }

  // --------------------------------------------------------------- comandos

  /// Publica em cmd e registra as pendências. Retorna a mensagem de erro,
  /// ou null se o comando foi publicado.
  String? _enviar(Map<String, Object> campos) {
    final e = _estado;
    if (_conexao != ConexaoApp.conectada) return 'App sem conexão com o broker.';
    if (e == null || !e.online) {
      return 'Dispositivo offline: o comando não seria recebido.';
    }
    if (e.repouso) {
      return 'Dispositivo em repouso, com o Wi-Fi desligado. Movimente a '
          'maquete para acordá-lo e tente de novo.';
    }
    if (!_mqtt.publicarComando(campos)) return 'Falha ao publicar o comando.';
    setState(() {
      campos.forEach((campo, valor) => _pendencias[campo] = Pendencia(valor));
    });
    return null;
  }

  String? _enviarLimites(double? tempMax, double? umidMax) => _enviar({
        if (tempMax != null) 'temp_max': tempMax,
        if (umidMax != null) 'umid_max': umidMax,
      });

  String? _enviarSessao(bool iniciar) {
    final erro = _enviar({'sessao': iniciar ? 'iniciar' : 'encerrar'});
    if (erro == null && iniciar) {
      // O ESP32 zera a contagem; o histórico local acompanha.
      setState(() {
        _historico.clear();
        _chaves.clear();
        _ultima = null;
      });
    }
    return erro;
  }

  void _executar(String? Function() acao) {
    final erro = acao();
    if (erro == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(erro)));
  }

  Future<void> _trocarBroker(ConfigBroker novo) async {
    await widget.preferencias.salvarBroker(novo);
    if (!mounted) return;
    setState(() {
      _broker = novo;
      _estado = null;
      _ultima = null;
      _ultimaChegada = null;
      _historico.clear();
      _chaves.clear();
      _pendencias.clear();
    });
    _mqtt.conectar(novo);
  }

  // ------------------------------------------------------------------- tela

  static const _titulos = ['Painel', 'Sessão', 'Configuração'];

  @override
  Widget build(BuildContext context) {
    final status = _status;

    return Scaffold(
      appBar: AppBar(
        title: Text(_titulos[_aba]),
        actions: [
          IconButton(
            tooltip: 'Sobre o protótipo',
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.pushNamed(context, SobreTela.rota),
          ),
        ],
      ),
      // IndexedStack mantém o estado de cada aba (ex.: slider em edição)
      // ao trocar de aba.
      body: SafeArea(
        child: IndexedStack(
          index: _aba,
          children: [
            PainelTela(
              status: status,
              detalhe: _detalhe(status),
              ultima: _ultima,
              estado: _estado,
            ),
            SessaoTela(
              estado: _estado,
              historico: _historico,
              pendencia: _pendencias['sessao'],
              aoIniciar: () => _executar(() => _enviarSessao(true)),
              aoEncerrar: () => _executar(() => _enviarSessao(false)),
            ),
            ConfigTela(
              estado: _estado,
              pendencias: _pendencias,
              broker: _broker,
              aoEnviarLimites: (t, u) => _executar(() => _enviarLimites(t, u)),
              aoTrocarBroker: _trocarBroker,
              aoAlternarTema: widget.aoAlternarTema,
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _aba,
        onTap: (i) => setState(() => _aba = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            activeIcon: Icon(Icons.dashboard),
            label: 'Painel',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.directions_walk),
            label: 'Sessão',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.tune),
            label: 'Configuração',
          ),
        ],
      ),
    );
  }
}
