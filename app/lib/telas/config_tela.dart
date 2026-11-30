import 'package:flutter/material.dart';

import '../config/contrato.dart';
import '../modelos/config_broker.dart';
import '../modelos/estado_dispositivo.dart';
import '../modelos/pendencia.dart';
import '../tema/app_tema.dart';
import '../util/formatos.dart';
import 'conexao_tela.dart';
import 'sobre_tela.dart';

/// Aba 3: limites do alerta (enviados ao ESP32) e preferências do app.
/// StatefulWidget porque os sliders têm estado local até o envio.
class ConfigTela extends StatefulWidget {
  const ConfigTela({
    super.key,
    required this.estado,
    required this.pendencias,
    required this.broker,
    required this.aoEnviarLimites,
    required this.aoTrocarBroker,
    required this.aoAlternarTema,
  });

  final EstadoDispositivo? estado;
  final Map<String, Pendencia> pendencias;
  final ConfigBroker broker;

  /// null em um dos parâmetros = não alterar aquele limite.
  final void Function(double? tempMax, double? umidMax) aoEnviarLimites;
  final ValueChanged<ConfigBroker> aoTrocarBroker;
  final ValueChanged<bool> aoAlternarTema;

  @override
  State<ConfigTela> createState() => _ConfigTelaState();
}

class _ConfigTelaState extends State<ConfigTela> {
  double _temp = 37;
  double _umid = 80;
  bool _editouTemp = false;
  bool _editouUmid = false;

  @override
  void initState() {
    super.initState();
    _sincronizar();
  }

  @override
  void didUpdateWidget(covariant ConfigTela antigo) {
    super.didUpdateWidget(antigo);
    _sincronizar();
  }

  /// Enquanto o slider não for mexido, ele mostra o valor pendente (comando
  /// enviado e ainda não confirmado) ou, sem pendência, o valor do dispositivo.
  void _sincronizar() {
    final e = widget.estado;
    final pendTemp = widget.pendencias['temp_max']?.valor;
    final pendUmid = widget.pendencias['umid_max']?.valor;
    if (!_editouTemp) {
      final v = pendTemp is double ? pendTemp : e?.tempMax;
      if (v != null) {
        _temp = v.clamp(Contrato.tempMin, Contrato.tempMax).toDouble();
      }
    }
    if (!_editouUmid) {
      final v = pendUmid is double ? pendUmid : e?.umidMax;
      if (v != null) {
        _umid = v.clamp(Contrato.umidMin, Contrato.umidMax).toDouble();
      }
    }
  }

  bool _difere(double? noDispositivo, double selecionado) =>
      noDispositivo == null || (noDispositivo - selecionado).abs() > 0.01;

  void _enviar() {
    final temp = _difere(widget.estado?.tempMax, _temp) ? _temp : null;
    final umid = _difere(widget.estado?.umidMax, _umid) ? _umid : null;
    if (temp == null && umid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Os valores já são os do dispositivo.')),
      );
      return;
    }
    widget.aoEnviarLimites(temp, umid);
    setState(() {
      _editouTemp = false;
      _editouUmid = false;
    });
  }

  Future<void> _abrirConexao() async {
    // Rota nomeada com argumento de ida (broker atual) e valor de retorno
    // (broker novo, ou null se o usuário voltou sem salvar).
    final resultado = await Navigator.pushNamed(
      context,
      ConexaoTela.rota,
      arguments: widget.broker,
    );
    if (!mounted) return;
    if (resultado is ConfigBroker) widget.aoTrocarBroker(resultado);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // Botão bloqueado enquanto houver limite enviado e ainda não confirmado.
    final aguardando = ['temp_max', 'umid_max'].any((campo) {
      final p = widget.pendencias[campo];
      return p != null && !p.expirou;
    });

    return ListView(
      padding: const EdgeInsets.all(Esp.md),
      children: [
        Text('Limites do alerta', style: tema.textTheme.titleMedium),
        const SizedBox(height: Esp.xs),
        Text(
          'Aplicados e salvos no ESP32. São parâmetros experimentais de '
          'bancada, sem significado clínico.',
          style: tema.textTheme.bodySmall,
        ),
        const SizedBox(height: Esp.md),
        _CartaoLimite(
          titulo: 'Temperatura máxima',
          valor: '${decimal(_temp)} °C',
          noDispositivo: '${decimal(widget.estado?.tempMax)} °C',
          pendencia: widget.pendencias['temp_max'],
          slider: Slider(
            value: _temp,
            min: Contrato.tempMin,
            max: Contrato.tempMax,
            divisions: ((Contrato.tempMax - Contrato.tempMin) * 2).round(),
            label: '${decimal(_temp)} °C',
            onChanged: (v) => setState(() {
              _temp = (v * 2).round() / 2; // passo de 0,5 °C
              _editouTemp = true;
            }),
          ),
        ),
        const SizedBox(height: Esp.sm),
        _CartaoLimite(
          titulo: 'Umidade relativa máxima',
          valor: '${decimal(_umid, casas: 0)} %',
          noDispositivo: '${decimal(widget.estado?.umidMax, casas: 0)} %',
          pendencia: widget.pendencias['umid_max'],
          slider: Slider(
            value: _umid,
            min: Contrato.umidMin,
            max: Contrato.umidMax,
            divisions: (Contrato.umidMax - Contrato.umidMin).round(),
            label: '${decimal(_umid, casas: 0)} %',
            onChanged: (v) => setState(() {
              _umid = v.roundToDouble(); // passo de 1 %
              _editouUmid = true;
            }),
          ),
        ),
        const SizedBox(height: Esp.md),
        FilledButton.icon(
          onPressed: aguardando ? null : _enviar,
          icon: const Icon(Icons.send),
          label: const Text('Enviar ao dispositivo'),
        ),
        const SizedBox(height: Esp.lg),
        const Divider(),
        Text('App', style: tema.textTheme.titleMedium),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.dns_outlined),
          title: const Text('Broker MQTT'),
          subtitle: Text('${widget.broker}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _abrirConexao,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.dark_mode_outlined),
          title: const Text('Tema escuro'),
          value: tema.brightness == Brightness.dark,
          onChanged: widget.aoAlternarTema,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.info_outline),
          title: const Text('Sobre o protótipo'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.pushNamed(context, SobreTela.rota),
        ),
      ],
    );
  }
}

class _CartaoLimite extends StatelessWidget {
  const _CartaoLimite({
    required this.titulo,
    required this.valor,
    required this.noDispositivo,
    required this.pendencia,
    required this.slider,
  });

  final String titulo;
  final String valor;
  final String noDispositivo;
  final Pendencia? pendencia;
  final Widget slider;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = pendencia;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Esp.md, Esp.md, Esp.md, Esp.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(titulo, style: tema.textTheme.titleSmall)),
                Text(
                  valor,
                  style: tema.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            slider,
            Text('No dispositivo: $noDispositivo', style: tema.textTheme.bodySmall),
            AnimatedOpacity(
              opacity: p == null ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              child: Text(
                p?.expirou == true
                    ? 'Sem confirmação do dispositivo. Tente de novo.'
                    : 'Aguardando confirmação do dispositivo…',
                style: tema.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
