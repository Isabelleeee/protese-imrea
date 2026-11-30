/// Comando publicado em cmd que o tópico estado ainda não confirmou.
class Pendencia {
  Pendencia(this.valor) : enviadaEm = DateTime.now();

  final Object valor;
  final DateTime enviadaEm;

  /// Passou de Contrato.timeoutComando sem confirmação.
  bool expirou = false;
}
