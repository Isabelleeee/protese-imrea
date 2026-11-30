import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../modelos/estado_dispositivo.dart';
import '../modelos/pendencia.dart';
import '../modelos/telemetria.dart';
import '../tema/app_tema.dart';
import '../util/formatos.dart';
import '../widgets/grafico_barras.dart';

/// Aba 2: iniciar/encerrar sessão e histórico das amostras recebidas.
class SessaoTela extends StatelessWidget {
  const SessaoTela({
    super.key,
    required this.estado,
    required this.historico,
    required this.pendencia,
    required this.aoIniciar,
    required this.aoEncerrar,
  });

  final EstadoDispositivo? estado;

  /// Em ordem cronológica (mais antiga primeiro).
  final List<Telemetria> historico;

  /// Comando de sessão aguardando confirmação, se houver.
  final Pendencia? pendencia;
  final VoidCallback aoIniciar;
  final VoidCallback aoEncerrar;

  /// 60 amostras = 5 min a 5 s.
  static const _janelaGrafico = 60;

  @override
  Widget build(BuildContext context) {
    // Item 0 = cabeçalho; os demais são as amostras, da mais recente para a
    // mais antiga. ListView.builder só constrói o que está visível.
    return ListView.builder(
      padding: const EdgeInsets.all(Esp.md),
      itemCount: historico.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return _cabecalho(context);
        return _ItemAmostra(amostra: historico[historico.length - i]);
      },
    );
  }

  Widget _cabecalho(BuildContext context) {
    final tema = Theme.of(context);
    final p = pendencia;
    final ativa = estado?.sessao == true;
    final aguardando = p != null && !p.expirou;

    final temps = historico.map((t) => t.temp).whereType<double>();
    final tempMaxima = temps.isEmpty ? null : temps.reduce(math.max);
    final emAlerta = historico.where((t) => t.emAlerta).length;
    final recentes = historico.length > _janelaGrafico
        ? historico.sublist(historico.length - _janelaGrafico)
        : historico;
    final limite = estado?.tempMax;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(Esp.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ativa ? 'Sessão em andamento' : 'Nenhuma sessão ativa',
                  style: tema.textTheme.titleLarge,
                ),
                const SizedBox(height: Esp.xs),
                Text(
                  'Iniciar zera a contagem de passadas no ESP32.',
                  style: tema.textTheme.bodySmall,
                ),
                const SizedBox(height: Esp.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: aguardando || ativa ? null : aoIniciar,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Iniciar'),
                      ),
                    ),
                    const SizedBox(width: Esp.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: aguardando || !ativa ? null : aoEncerrar,
                        icon: const Icon(Icons.stop),
                        label: const Text('Encerrar'),
                      ),
                    ),
                  ],
                ),
                AnimatedOpacity(
                  opacity: p == null ? 0 : 1,
                  duration: const Duration(milliseconds: 300),
                  child: Padding(
                    padding: const EdgeInsets.only(top: Esp.sm),
                    child: Text(
                      p?.expirou == true
                          ? 'Sem confirmação do dispositivo. Tente de novo.'
                          : 'Aguardando confirmação do dispositivo…',
                      style: tema.textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Esp.md),
        Row(
          children: [
            _Resumo(rotulo: 'Amostras', valor: '${historico.length}'),
            _Resumo(rotulo: 'Temp. máxima', valor: '${decimal(tempMaxima)} °C'),
            _Resumo(rotulo: 'Em alerta', valor: '$emAlerta'),
          ],
        ),
        const SizedBox(height: Esp.lg),
        Text(
          'Temperatura, últimas ${recentes.length} amostras',
          style: tema.textTheme.titleMedium,
        ),
        const SizedBox(height: Esp.sm),
        if (recentes.isEmpty)
          Text(
            'Nenhuma amostra recebida desde que o app abriu ou a sessão foi iniciada.',
            style: tema.textTheme.bodyMedium,
          )
        else
          GraficoBarras(
            valores: recentes.map((t) => t.temp).toList(),
            minimo: 20,
            maximo: math.max(40.0, (limite ?? 37.0) + 3),
            limite: limite,
          ),
        const SizedBox(height: Esp.lg),
        Text('Amostras recebidas', style: tema.textTheme.titleMedium),
      ],
    );
  }
}

class _Resumo extends StatelessWidget {
  const _Resumo({required this.rotulo, required this.valor});

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            valor,
            style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(rotulo, style: tema.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ItemAmostra extends StatelessWidget {
  const _ItemAmostra({required this.amostra});

  final Telemetria amostra;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final t = amostra;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        t.emAlerta ? Icons.vibration : Icons.circle,
        size: t.emAlerta ? 24 : 10,
        color: t.emAlerta ? esquema.error : esquema.primary,
      ),
      title: Text(
        '${hora(t.instante)}   ${t.passadas} passadas, ${t.cadencia} passos/min',
      ),
      subtitle: Text(
        '${decimal(t.temp)} °C, ${decimal(t.umid, casas: 0)} % UR'
        '${t.tsEhEpoch ? '' : ' (horário de chegada)'}',
      ),
    );
  }
}
