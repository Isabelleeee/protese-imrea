import 'package:flutter/material.dart';

import '../modelos/status.dart';

/// Tokens de espaçamento (múltiplos de 4).
class Esp {
  Esp._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
}

/// Tokens de raio de borda.
class Raio {
  Raio._();
  static const double sm = 8;
  static const double md = 12;
}

/// ThemeData claro e escuro gerados a partir de uma única cor-semente
/// (Material 3 deriva o restante do ColorScheme).
class AppTema {
  AppTema._();

  /// Azul-petróleo.
  static const Color semente = Color(0xFF1F5F6B);

  static ThemeData claro() => _base(Brightness.light);
  static ThemeData escuro() => _base(Brightness.dark);

  static ThemeData _base(Brightness brilho) {
    final esquema = ColorScheme.fromSeed(seedColor: semente, brightness: brilho);
    return ThemeData(useMaterial3: true, colorScheme: esquema);
  }
}

/// Cores semânticas de status. Ficam fora do ColorScheme porque precisam
/// significar a mesma coisa nos dois temas: verde online, âmbar sem dados,
/// azul repouso, vermelho offline, cinza sem informação.
class CoresStatus {
  CoresStatus._();

  static Color fundo(StatusDispositivo s, Brightness brilho) {
    final escuro = brilho == Brightness.dark;
    return switch (s) {
      StatusDispositivo.online =>
        escuro ? const Color(0xFF1E6B34) : const Color(0xFF2E7D32),
      StatusDispositivo.semDados => const Color(0xFFF2B233),
      StatusDispositivo.repouso =>
        escuro ? const Color(0xFF1F4E8C) : const Color(0xFF1565C0),
      StatusDispositivo.offline =>
        escuro ? const Color(0xFF8E2424) : const Color(0xFFC62828),
      StatusDispositivo.aguardando ||
      StatusDispositivo.appSemBroker =>
        escuro ? const Color(0xFF4A4F55) : const Color(0xFF5F6368),
    };
  }

  /// Texto sobre o fundo: escuro só no âmbar, branco nos demais.
  static Color texto(StatusDispositivo s) => s == StatusDispositivo.semDados
      ? const Color(0xFF1F1F1F)
      : Colors.white;

  static IconData icone(StatusDispositivo s) => switch (s) {
        StatusDispositivo.online => Icons.sensors,
        StatusDispositivo.semDados => Icons.hourglass_empty,
        StatusDispositivo.repouso => Icons.bedtime_outlined,
        StatusDispositivo.offline => Icons.power_off_outlined,
        StatusDispositivo.aguardando => Icons.sync,
        StatusDispositivo.appSemBroker => Icons.cloud_off_outlined,
      };
}
