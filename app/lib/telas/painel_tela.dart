import 'package:flutter/material.dart';

import '../modelos/estado_dispositivo.dart';
import '../modelos/status.dart';
import '../modelos/telemetria.dart';
import '../tema/app_tema.dart';
import '../util/formatos.dart';
import '../widgets/cartao_medida.dart';
import '../widgets/faixa_status.dart';

/// Aba 1: última telemetria e estado do dispositivo. Só exibe dados.
class PainelTela extends StatelessWidget {
  const PainelTela({
    super.key,
    required this.status,
    required this.detalhe,
    required this.ultima,
    required this.estado,
  });

  final StatusDispositivo status;
  final String detalhe;
  final Telemetria? ultima;
  final EstadoDispositivo? estado;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final t = ultima;
    final e = estado;
    // Layout responsivo: 2 colunas no celular, 4 em tela larga (tablet/paisagem).
    final colunas = MediaQuery.sizeOf(context).width >= 600 ? 4 : 2;

    return ListView(
      padding: const EdgeInsets.all(Esp.md),
      children: [
        FaixaStatus(status: status, detalhe: detalhe),
        const SizedBox(height: Esp.md),
        _LinhaAlerta(alerta: t?.alerta, estado: e),
        const SizedBox(height: Esp.md),
        GridView.count(
          crossAxisCount: colunas,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: Esp.sm,
          crossAxisSpacing: Esp.sm,
          childAspectRatio: 1.2,
          children: [
            CartaoMedida(
              icone: Icons.directions_walk,
              titulo: 'Passadas',
              valor: t == null ? '—' : '${t.passadas}',
              rodape: 'desde o início da sessão',
            ),
            CartaoMedida(
              icone: Icons.speed,
              titulo: 'Cadência',
              valor: t == null ? '—' : '${t.cadencia}',
              unidade: 'passos/min',
              rodape: 'estimada (2 × passadas/min)',
            ),
            CartaoMedida(
              icone: Icons.thermostat,
              titulo: 'Temperatura',
              valor: decimal(t?.temp),
              unidade: '°C',
              rodape: 'limite ${decimal(e?.tempMax)} °C',
              destaque: t?.alerta == 'temp',
            ),
            CartaoMedida(
              icone: Icons.water_drop_outlined,
              titulo: 'Umidade relativa',
              valor: decimal(t?.umid, casas: 0),
              unidade: '%',
              rodape: 'limite ${decimal(e?.umidMax, casas: 0)} %',
              destaque: t?.alerta == 'umid',
            ),
          ],
        ),
        if (t != null)
          Padding(
            padding: const EdgeInsets.only(top: Esp.sm),
            child: Text(
              t.tsEhEpoch
                  ? 'Leitura de ${hora(t.instante)}.'
                  : 'Leitura recebida às ${hora(t.instante)} (o ESP32 ainda não '
                      'sincronizou o relógio pela rede).',
              style: tema.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: Esp.lg),
        Text('Dispositivo', style: tema.textTheme.titleMedium),
        const SizedBox(height: Esp.sm),
        Card(
          elevation: 0,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.battery_std),
                title: const Text('Bateria'),
                trailing: Text(
                  e?.bateriaPct == null
                      ? '—'
                      : '${e!.bateriaPct} % (${decimal(e.vbat, casas: 2)} V)',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.wifi),
                title: const Text('Sinal Wi-Fi (RSSI)'),
                trailing: Text(e?.rssi == null ? '—' : '${e!.rssi} dBm'),
              ),
              ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: const Text('Sessão'),
                trailing: Text(
                  e == null ? '—' : (e.sessao ? 'ativa' : 'encerrada'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Linha fixa "Alerta local". Muda de cor (AnimatedContainer) quando o ESP32
/// informa alerta. Quem aciona o motor é o ESP32; o app só reflete.
class _LinhaAlerta extends StatelessWidget {
  const _LinhaAlerta({required this.alerta, required this.estado});

  final String? alerta;
  final EstadoDispositivo? estado;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final ativo = alerta == 'temp' || alerta == 'umid';
    final cor = ativo ? esquema.onErrorContainer : esquema.onSurfaceVariant;
    final texto = switch (alerta) {
      'temp' => 'temperatura acima de ${decimal(estado?.tempMax)} °C. '
          'O ESP32 acionou o motor de vibração.',
      'umid' => 'umidade acima de ${decimal(estado?.umidMax, casas: 0)} %. '
          'O ESP32 acionou o motor de vibração.',
      null => 'sem telemetria ainda.',
      _ => 'nenhum limite ultrapassado.',
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: Esp.md, vertical: 12),
      decoration: BoxDecoration(
        color: ativo ? esquema.errorContainer : esquema.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(Raio.sm),
      ),
      child: Row(
        children: [
          Icon(ativo ? Icons.vibration : Icons.check_circle_outline, color: cor),
          const SizedBox(width: Esp.sm),
          Expanded(
            child: Text('Alerta local: $texto', style: TextStyle(color: cor)),
          ),
        ],
      ),
    );
  }
}
