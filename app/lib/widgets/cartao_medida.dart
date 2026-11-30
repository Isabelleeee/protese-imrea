import 'package:flutter/material.dart';

import '../tema/app_tema.dart';

/// Cartão de uma grandeza: ícone + título, valor grande + unidade, rodapé.
class CartaoMedida extends StatelessWidget {
  const CartaoMedida({
    super.key,
    required this.icone,
    required this.titulo,
    required this.valor,
    this.unidade,
    this.rodape,
    this.destaque = false,
  });

  final IconData icone;
  final String titulo;
  final String valor;
  final String? unidade;
  final String? rodape;

  /// true quando esta grandeza é a causa do alerta atual.
  final bool destaque;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final corConteudo = destaque ? esquema.onErrorContainer : esquema.onSurface;
    final unidade = this.unidade;
    final rodape = this.rodape;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(Esp.md),
      decoration: BoxDecoration(
        color: destaque
            ? esquema.errorContainer
            : esquema.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(Raio.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 18, color: corConteudo),
              const SizedBox(width: Esp.sm),
              Expanded(
                child: Text(
                  titulo,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.labelLarge?.copyWith(color: corConteudo),
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  valor,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.headlineMedium?.copyWith(
                    color: corConteudo,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (unidade != null) ...[
                const SizedBox(width: Esp.xs),
                Text(
                  unidade,
                  style: tema.textTheme.bodyMedium?.copyWith(color: corConteudo),
                ),
              ],
            ],
          ),
          if (rodape != null)
            Text(
              rodape,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.bodySmall?.copyWith(color: corConteudo),
            ),
        ],
      ),
    );
  }
}
