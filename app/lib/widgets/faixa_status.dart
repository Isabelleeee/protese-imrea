import 'package:flutter/material.dart';

import '../modelos/status.dart';
import '../tema/app_tema.dart';

/// Faixa colorida do topo do painel. A cor anima (AnimatedContainer) quando
/// o status muda, para a mudança ser percebida sem ler o texto.
class FaixaStatus extends StatelessWidget {
  const FaixaStatus({super.key, required this.status, required this.detalhe});

  final StatusDispositivo status;
  final String detalhe;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final corTexto = CoresStatus.texto(status);
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(Esp.md),
        decoration: BoxDecoration(
          color: CoresStatus.fundo(status, tema.brightness),
          borderRadius: BorderRadius.circular(Raio.md),
        ),
        child: Row(
          children: [
            Icon(CoresStatus.icone(status), color: corTexto, size: 32),
            const SizedBox(width: Esp.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status.rotulo,
                    style: tema.textTheme.titleLarge
                        ?.copyWith(color: corTexto, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: Esp.xs),
                  Text(
                    detalhe,
                    style: tema.textTheme.bodyMedium?.copyWith(color: corTexto),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
