# Prótese IoT — aplicativo (Flutter)

# 

# Aplicativo do projeto de extensão IMREA, Tema A (prótese instrumentada). Exibe a telemetria e o estado do protótipo com ESP32, altera os limites do alerta e inicia/encerra sessões por MQTT. Todas as decisões de alerta ficam no ESP32: o dispositivo funciona com o celular desligado.

# 

# Protótipo didático. Não é dispositivo médico.

# 

# Como rodar

# 

# Pré-requisitos: Flutter 3.22 ou superior e um celular Android com depuração USB ativa.

# 

# bash

# cd app

# flutter pub get

# flutter devices                 # confere se o celular aparece

# flutter run -d <id\_do\_celular>  # debug, com hot reload

# flutter build apk --release     # gera build/app/outputs/flutter-apk/app-release.apk

# flutter install -d <id\_do\_celular>

# 

# A permissão android.permission.INTERNET já está no AndroidManifest.xml; sem ela o build de release não conecta ao broker.

# 

# O app usa MqttServerClient (TCP), o mesmo transporte do ESP32. Ele roda em Android e iOS e não roda no Flutter Web (flutter run -d chrome).

# 

# Estrutura

# lib/

# &#x20; main.dart                    MaterialApp, temas claro/escuro, rotas nomeadas

# &#x20; config/contrato.dart         tópicos, faixas aceitas e tempos do contrato MQTT

# &#x20; modelos/

# &#x20;   telemetria.dart            parse do tópico telemetria

# &#x20;   estado\_dispositivo.dart    parse do tópico estado (inclui last will)

# &#x20;   status.dart                enum dos 6 status exibidos

# &#x20;   pendencia.dart             comando enviado e ainda não confirmado

# &#x20;   config\_broker.dart         host e porta do broker

# &#x20; servicos/

# &#x20;   mqtt\_servico.dart          conexão, reconexão, assinatura e publicação

# &#x20;   preferencias.dart          SharedPreferences (broker e tema)

# &#x20; tema/app\_tema.dart           tokens (espaçamento, raio), ThemeData, cores de status

# &#x20; telas/

# &#x20;   shell\_tela.dart            "/" AppBar + BottomNavigationBar; guarda o estado

# &#x20;   painel\_tela.dart           aba 1: última leitura e dados do dispositivo

# &#x20;   sessao\_tela.dart           aba 2: iniciar/encerrar, gráfico e histórico

# &#x20;   config\_tela.dart           aba 3: limites, broker, tema

# &#x20;   conexao\_tela.dart          "/conexao" edição do broker (argumento + retorno)

# &#x20;   sobre\_tela.dart            "/sobre" limites éticos e legenda dos status

# &#x20; widgets/                     faixa de status, cartão de medida, gráfico de barras

# &#x20; util/formatos.dart           hora, vírgula decimal, "há N s"

# 

# O estado do dispositivo fica num único StatefulWidget (ShellTela). As abas recebem dados por parâmetro e devolvem ações por callback; toda atualização passa por setState.

# 

# Contrato MQTT

# 

# Base: imrea/grupoA/protese/. Broker padrão: test.mosquitto.org:1883 (alterável no app; tem que ser o mesmo MQTT\_HOST/MQTT\_PORT do firmware).

# 

# Tópico	Sentido	QoS (assinatura/publicação no app)	Retain	Periodicidade

# telemetria	ESP32 → app	0	não	5 s

# estado	ESP32 → app	1	sim	ao conectar, a cada 60 s e após cada comando

# cmd	app → ESP32	1	não	sob demanda

# 

# Last will em estado, com retain: {"online":false}.

# 

# json

# // telemetria

# {"ts":1763400000,"passadas":42,"cad":96,"temp":31.5,"umid":72.0,"alerta":"ok"}

# // estado

# {"online":true,"bat":87,"vbat":4.91,"rssi":-61,"sessao":true,"repouso":false,"temp\_max":37.0,"umid\_max":80.0}

# // cmd (campos podem ir juntos)

# {"temp\_max":36.5}   {"umid\_max":85}   {"sessao":"iniciar"}   {"sessao":"encerrar"}

# Campo	Unidade	Observação

# ts	s	epoch UTC se o ESP32 sincronizou NTP; senão, segundos desde o boot

# passadas	ciclos	da perna instrumentada, desde o início da sessão

# cad	passos/min	2 × passadas/min (assume marcha simétrica)

# temp	°C	null se a leitura do DHT11 falhou

# umid	% UR	null se a leitura do DHT11 falhou

# alerta	—	"ok", "temp" ou "umid"

# bat	%	estimada pela tensão

# vbat	V	tensão das pilhas

# rssi	dBm	sinal Wi-Fi do ESP32

# temp\_max	°C	faixa aceita 20–50

# umid\_max	% UR	faixa aceita 20–100

# 

# cmd não usa retain: um {"sessao":"iniciar"} retido seria reaplicado a cada reconexão do ESP32 e zeraria a contagem.

# 

# Tratamento de conexão e de dados

# Situação	Como o app detecta	O que o app faz

# App sem broker	estado da conexão do cliente MQTT	status "App desconectado"; nova tentativa a cada 5 s; após a primeira conexão, autoReconnect refaz as assinaturas

# ESP32 caiu	last will {"online":false} em estado	status "Dispositivo offline"; mantém os últimos valores conhecidos; bloqueia comandos

# ESP32 em light sleep	estado com repouso:true	status "Em repouso"; bloqueia comandos (o Wi-Fi está desligado e o comando se perderia)

# Estado online sem telemetria	nenhuma telemetria há mais de 15 s (3 períodos)	status "Sem dados recentes"

# Comando sem resposta	estado não confirma o valor em 10 s	mensagem "Sem confirmação do dispositivo" e botão liberado de novo

# Rajada após reconexão	amostras com ts já recebido	descarta repetidas (chave ts:passadas) e ordena por ts

# ESP32 sem NTP	ts < 1600000000	usa o horário de chegada e avisa na tela

# Falha do DHT11	temp/umid = null	exibe "—" e deixa a barra vazia no gráfico

# 

# Um comando fica pendente até o estado voltar com o valor enviado.

# 

# Teste sem o hardware (MQTT Explorer)

# Conectar o MQTT Explorer em test.mosquitto.org:1883 e o app no mesmo broker.

# Publicar em imrea/grupoA/protese/estado, com retain: {"online":true,"bat":80,"vbat":5.6,"rssi":-60,"sessao":false,"repouso":false,"temp\_max":37.0,"umid\_max":80.0}

# Publicar algumas vezes em imrea/grupoA/protese/telemetria: {"ts":1763400000,"passadas":10,"cad":90,"temp":30.5,"umid":65.0,"alerta":"ok"} (alterar ts a cada envio; "alerta":"temp" mostra o alerta no painel).

# No app, enviar um limite e conferir o JSON em cmd no MQTT Explorer. Para confirmar, publicar de novo o estado com o valor novo.

# Publicar {"online":false} em estado para simular o last will.

# Ao terminar, apagar o retain: publicar mensagem vazia com retain em estado.

# Limitações

# Broker público, sem TLS e sem autenticação: qualquer pessoa que conheça o tópico pode ler as mensagens ou publicar em cmd. Aceitável para a bancada porque não há dado identificável; um uso real exigiria broker próprio com usuário, senha e TLS.

# O histórico fica só na memória (até 720 amostras, 1 h a 5 s). Fechar o app apaga o histórico.

# Sem integração REST: a comunicação com o dispositivo é toda por MQTT.

# Conceitos da disciplina aplicados

# Conceito (plano de ensino)	Onde

# StatelessWidget / StatefulWidget, Widget Tree	todas as telas

# Row, Column, Expanded, Flexible, Spacer	cartao\_medida.dart, grafico\_barras.dart, sessao\_tela.dart

# Layout responsivo com MediaQuery	painel\_tela.dart (2 ou 4 colunas)

# Container, BoxDecoration, Stack, Align	faixa\_status.dart, grafico\_barras.dart

# Estado com setState	shell\_tela.dart, config\_tela.dart, conexao\_tela.dart

# ListView, ListView.builder, GridView	sessao\_tela.dart, painel\_tela.dart

# Navigator, rotas nomeadas, argumentos e retorno	main.dart, config\_tela.dart → conexao\_tela.dart

# BottomNavigationBar	shell\_tela.dart

# ThemeData, tokens, dark mode	tema/app\_tema.dart, main.dart

# AnimatedContainer, AnimatedOpacity	faixa de status, linha de alerta, avisos de pendência

# SharedPreferences	servicos/preferencias.dart

# Componentização / widgets reutilizáveis	widgets/

