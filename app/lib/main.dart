import 'package:flutter/material.dart';

import 'servicos/preferencias.dart';
import 'telas/conexao_tela.dart';
import 'telas/shell_tela.dart';
import 'telas/sobre_tela.dart';
import 'tema/app_tema.dart';

/// Ponto de entrada. As preferências (broker e tema) são carregadas antes do
/// primeiro frame para o app já abrir com a configuração salva.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferencias = await Preferencias.carregar();
  runApp(ProteseApp(preferencias: preferencias));
}

class ProteseApp extends StatefulWidget {
  const ProteseApp({super.key, required this.preferencias});

  final Preferencias preferencias;

  @override
  State<ProteseApp> createState() => _ProteseAppState();
}

class _ProteseAppState extends State<ProteseApp> {
  // Único estado que fica na raiz: claro ou escuro, porque quem aplica o
  // ThemeData é o MaterialApp.
  late bool _escuro = widget.preferencias.temaEscuro;

  void _alternarTema(bool escuro) {
    setState(() => _escuro = escuro);
    widget.preferencias.salvarTemaEscuro(escuro);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prótese IoT',
      debugShowCheckedModeBanner: false,
      theme: AppTema.claro(),
      darkTheme: AppTema.escuro(),
      themeMode: _escuro ? ThemeMode.dark : ThemeMode.light,
      // Rotas nomeadas. A ShellTela lê o tema atual pelo Theme.of(context);
      // por isso recebe só o callback de troca, e não o valor.
      initialRoute: ShellTela.rota,
      routes: {
        ShellTela.rota: (_) => ShellTela(
              preferencias: widget.preferencias,
              aoAlternarTema: _alternarTema,
            ),
        ConexaoTela.rota: (_) => const ConexaoTela(),
        SobreTela.rota: (_) => const SobreTela(),
      },
    );
  }
}
