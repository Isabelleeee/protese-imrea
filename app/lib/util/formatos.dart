String _dois(int n) => n.toString().padLeft(2, '0');

/// HH:mm:ss no fuso do celular.
String hora(DateTime t) =>
    '${_dois(t.hour)}:${_dois(t.minute)}:${_dois(t.second)}';

/// Número com vírgula decimal; "—" quando não há leitura.
String decimal(double? v, {int casas = 1}) =>
    v == null ? '—' : v.toStringAsFixed(casas).replaceAll('.', ',');

/// "8 s" ou "2 min 10 s".
String tempoDesde(DateTime t) {
  final s = DateTime.now().difference(t).inSeconds;
  return s < 60 ? '$s s' : '${s ~/ 60} min ${s % 60} s';
}
