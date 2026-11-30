# Prótese instrumentada — IMREA, Tema A

Protótipo didático de IoT para registro de passadas e monitoramento de temperatura e
umidade em uma maquete de encaixe de prótese de membro inferior. Projeto de extensão das
disciplinas Desenvolvimento de Sistemas IoT e Desenvolvimento Mobile (Universidade
Presbiteriana Mackenzie), em parceria com o Instituto de Medicina Física e Reabilitação
(IMREA).

> **Não é dispositivo médico.** Protótipo validado apenas em bancada, sem testes em
> pacientes e sem coleta de dados identificáveis. Qualquer uso com pacientes exigiria
> aprovação em Comitê de Ética em Pesquisa e enquadramento regulatório próprio.

## Estrutura

```
firmware/protese_firmware/   firmware do ESP32 (Arduino IDE)
app/                         aplicativo Android (Flutter)
docs/                        esquemático e relatório
```

## Arquitetura

```
MPU-6050 (50 Hz) ─┐                                   ┌─> Aplicativo (Android)
DHT11 (2 s) ──────┼─> ESP32 ──Wi-Fi/MQTT──> Broker ───┤
Bateria (ADC) ────┘     │                              └── cmd (limites, sessão)
                        └─> motor de vibração (alerta local, sem depender da rede)
```

Toda a decisão de alerta acontece no ESP32. O aplicativo exibe, configura e comanda; o
dispositivo continua funcionando com o celular desligado.

## Firmware

Placa: ESP32 Dev Module (DevKit V1, 30 pinos), núcleo Arduino 3.x.
Bibliotecas: PubSubClient (Nick O'Leary), DHT sensor library e Adafruit Unified Sensor.

1. Abrir `firmware/protese_firmware/protese_firmware.ino` na Arduino IDE.
2. Preencher `WIFI_SSID` e `WIFI_PASS` (rede de 2,4 GHz). **Não versionar as credenciais.**
3. Ajustar `EIXO_GIRO`, `SINAL_PICO` e `LIMIAR_DPS` com a IMU presa na maquete.
4. Gravar com a chave das pilhas desligada.

| Sinal | Pino |
| --- | --- |
| SDA / SCL (MPU-6050) | GPIO21 / GPIO22 |
| INT da IMU | GPIO27 |
| Dados do DHT11 | GPIO4 |
| Motor (via BC547/BC548) | GPIO25 |
| Tensão das pilhas (divisor 1:3) | GPIO34 |

## Aplicativo

Flutter 3.50 / Dart 3.14, pacotes `mqtt_client` e `shared_preferences`. Roda em Android;
não roda no Flutter Web (usa MQTT por TCP).

```bash
cd app
flutter pub get
flutter run            # debug no celular conectado
flutter build apk --release
```

Detalhes da estrutura e do tratamento de conexão em [`app/README.md`](app/README.md).

## Contrato MQTT

Broker `test.mosquitto.org:1883`, base `imrea/grupoA/protese/`.

| Tópico | Sentido | Retain | Periodicidade |
| --- | --- | --- | --- |
| `telemetria` | ESP32 → app | não | 5 s |
| `estado` | ESP32 → app | sim | ao conectar, a cada 60 s e após cada comando |
| `cmd` | app → ESP32 | não | sob demanda |

Last will em `estado`, com retain: `{"online":false}`.

```json
{"ts":1763400000,"passadas":42,"cad":96,"temp":31.5,"umid":72.0,"alerta":"ok"}
{"online":true,"bat":87,"vbat":5.91,"rssi":-61,"sessao":true,"repouso":false,"temp_max":37.0,"umid_max":80.0}
{"temp_max":36.5}   {"umid_max":85}   {"sessao":"iniciar"}   {"sessao":"encerrar"}
```

## Autores

- Isabelle da Costa Lopes
- Murilo Rocha Regatieri
- Artur Siqueira Sudré
