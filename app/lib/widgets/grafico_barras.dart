import 'package:flutter/material.dart';

/// Gráfico de barras simples feito só com widgets de layout
/// (Row + Expanded + FractionallySizedBox), sem biblioteca externa.
/// A linha horizontal marca o limite; barras acima dele ficam na cor de erro.
class GraficoBarras extends StatelessWidget {
  const GraficoBarras({
    super.key,
    required this.valores,
    required this.minimo,
    required this.maximo,
    this.limite,
    this.altura = 120,
  });

  /// null = leitura falhou (barra vazia naquela posição).
  final List<double?> valores;
  final double minimo;
  final double maximo;
  final double? limite;
  final double altura;

  double _fracao(double v) =>
      ((v - minimo) / (maximo - minimo)).clamp(0.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final lim = limite;

    return SizedBox(
      height: altura,
      child: Stack(
        children: [
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final v in valores)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: v == null
                          ? const SizedBox.shrink()
                          : FractionallySizedBox(
                              heightFactor:
                                  _fracao(v).clamp(0.03, 1.0).toDouble(),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: lim != null && v > lim
                                      ? esquema.error
                                      : esquema.primary,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ),
          if (lim != null)
            // Alignment.y vai de -1 (topo) a 1 (base).
            Align(
              alignment: Alignment(0, 1 - 2 * _fracao(lim)),
              child: Container(height: 1.5, color: esquema.error),
            ),
        ],
      ),
    );
  }
}
