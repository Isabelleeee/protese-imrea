import 'package:flutter/material.dart';

import '../modelos/config_broker.dart';
import '../tema/app_tema.dart';

/// Rota /conexao. Recebe o broker atual como argumento e devolve o novo
/// com Navigator.pop. O endereço precisa ser o mesmo do firmware.
class ConexaoTela extends StatefulWidget {
  const ConexaoTela({super.key});

  static const rota = '/conexao';

  @override
  State<ConexaoTela> createState() => _ConexaoTelaState();
}

class _ConexaoTelaState extends State<ConexaoTela> {
  final _form = GlobalKey<FormState>();
  final _host = TextEditingController();
  final _porta = TextEditingController();
  bool _iniciado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Os argumentos da rota só ficam disponíveis com o context montado.
    if (_iniciado) return;
    _iniciado = true;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final atual = arg is ConfigBroker ? arg : ConfigBroker.padrao;
    _host.text = atual.host;
    _porta.text = '${atual.porta}';
  }

  @override
  void dispose() {
    _host.dispose();
    _porta.dispose();
    super.dispose();
  }

  void _preencher(String host) => setState(() {
        _host.text = host;
        _porta.text = '1883';
      });

  void _salvar() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      ConfigBroker(_host.text.trim(), int.parse(_porta.text.trim())),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Broker MQTT')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(Esp.md),
          children: [
            Text(
              'Use o mesmo endereço e porta configurados no firmware '
              '(MQTT_HOST e MQTT_PORT). O app conecta por TCP, como o ESP32.',
              style: tema.textTheme.bodyMedium,
            ),
            const SizedBox(height: Esp.md),
            TextFormField(
              controller: _host,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Endereço',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return 'Informe o endereço do broker.';
                if (t.contains(' ') || t.contains('://')) {
                  return 'Só o host, sem espaço e sem "mqtt://".';
                }
                return null;
              },
            ),
            const SizedBox(height: Esp.md),
            TextFormField(
              controller: _porta,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Porta',
                helperText: '1883 = MQTT sem TLS',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final p = int.tryParse(v?.trim() ?? '');
                if (p == null || p < 1 || p > 65535) return 'Porta entre 1 e 65535.';
                return null;
              },
            ),
            const SizedBox(height: Esp.md),
            Wrap(
              spacing: Esp.sm,
              children: [
                ActionChip(
                  label: const Text('test.mosquitto.org'),
                  onPressed: () => _preencher('test.mosquitto.org'),
                ),
                ActionChip(
                  label: const Text('broker.hivemq.com'),
                  onPressed: () => _preencher('broker.hivemq.com'),
                ),
              ],
            ),
            const SizedBox(height: Esp.lg),
            FilledButton(onPressed: _salvar, child: const Text('Salvar e reconectar')),
          ],
        ),
      ),
    );
  }
}
