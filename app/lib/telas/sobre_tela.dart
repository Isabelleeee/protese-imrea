import 'package:flutter/material.dart';

import '../config/contrato.dart';
import '../modelos/status.dart';
import '../tema/app_tema.dart';

/// Rota /sobre: finalidade, limites éticos e significado de cada status.
class SobreTela extends StatelessWidget {
  const SobreTela({super.key});

  static const rota = '/sobre';

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    Widget titulo(String t) => Padding(
          padding: const EdgeInsets.only(top: Esp.lg, bottom: Esp.sm),
          child: Text(t, style: tema.textTheme.titleMedium),
        );
    Widget paragrafo(String t) => Padding(
          padding: const EdgeInsets.only(bottom: Esp.sm),
          child: Text(t, style: tema.textTheme.bodyMedium),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Sobre o protótipo')),
      body: ListView(
        padding: const EdgeInsets.all(Esp.md),
        children: [
          paragrafo(
            'Aplicativo do projeto de extensão das disciplinas Desenvolvimento '
            'de Sistemas IoT e Desenvolvimento Mobile (Universidade Presbiteriana '
            'Mackenzie), em parceria com o IMREA. Exibe os dados de um protótipo '
            'de bancada com ESP32 instalado em uma maquete de encaixe de prótese '
            'de membro inferior.',
          ),
          titulo('Limites de uso'),
          paragrafo(
            'Protótipo didático. Não é dispositivo médico e não se destina a '
            'diagnóstico, tratamento ou monitoramento clínico. Não foi testado '
            'em pacientes nem instalado em prótese em uso.',
          ),
          paragrafo(
            'Os limites de temperatura e umidade são parâmetros experimentais, '
            'sem significado clínico. Nenhum dado identificável é coletado ou '
            'transmitido.',
          ),
          paragrafo(
            'Qualquer uso com pacientes exigiria aprovação em Comitê de Ética em '
            'Pesquisa e enquadramento regulatório como dispositivo médico.',
          ),
          titulo('Quem decide o alerta'),
          paragrafo(
            'O ESP32. Ele compara as leituras com os limites e aciona o motor de '
            'vibração mesmo com o celular desligado ou sem rede. O app exibe os '
            'dados, altera os limites e inicia ou encerra a sessão.',
          ),
          titulo('Significado de cada status'),
          for (final s in StatusDispositivo.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: CoresStatus.fundo(s, tema.brightness),
                child: Icon(CoresStatus.icone(s), size: 16, color: CoresStatus.texto(s)),
              ),
              title: Text(s.rotulo),
              subtitle: Text(s.descricao),
            ),
          titulo('Tópicos MQTT'),
          paragrafo('${Contrato.topicoTelemetria}  (dispositivo → app, a cada 5 s)'),
          paragrafo('${Contrato.topicoEstado}  (dispositivo → app, retain, last will)'),
          paragrafo('${Contrato.topicoCmd}  (app → dispositivo)'),
        ],
      ),
    );
  }
}
