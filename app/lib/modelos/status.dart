/// Situação do dispositivo vista pelo app. A ordem de avaliação está em
/// ShellTela._status: conexão do próprio app, depois o tópico estado, por
/// último a chegada de telemetria.
enum StatusDispositivo {
  appSemBroker(
    'App desconectado',
    'O próprio app não está conectado ao broker. Verifique a internet do '
        'celular e o endereço do broker em Configuração.',
  ),
  aguardando(
    'Aguardando dispositivo',
    'O app está conectado ao broker, mas ainda não recebeu nenhuma mensagem '
        'no tópico estado.',
  ),
  online(
    'Dispositivo online',
    'O estado indica online e a telemetria está chegando a cada 5 s.',
  ),
  semDados(
    'Sem dados recentes',
    'O último estado indica online, mas não chega telemetria há mais de 15 s.',
  ),
  repouso(
    'Em repouso',
    'O ESP32 entrou em light sleep por inatividade e desligou o Wi-Fi. '
        'Movimentar a maquete o acorda. Comandos enviados nesse estado se perdem.',
  ),
  offline(
    'Dispositivo offline',
    'O broker publicou o last will: o ESP32 perdeu a conexão sem se '
        'desconectar normalmente (desligado, sem bateria ou sem Wi-Fi).',
  );

  const StatusDispositivo(this.rotulo, this.descricao);

  final String rotulo;
  final String descricao;
}
