/*
 * protese_firmware — firmware integrado do protótipo
 * Projeto de extensão IMREA · Tema A (prótese instrumentada) · Desenvolvimento de Sistemas IoT
 *
 * O que faz
 *   - IMU MPU-6050 a 50 Hz: filtro passa-baixa (~5 Hz) + limiar + período refratário
 *     -> conta PASSADAS da perna instrumentada (1 pico de giro por ciclo da perna).
 *   - DHT11 a cada 2 s (lido no núcleo 0): temperatura e umidade dentro do encaixe.
 *   - Alerta LOCAL (motor de vibração) quando temperatura ou umidade passam do limite.
 *     A decisão é toda do ESP32: funciona com o celular desligado ou sem rede.
 *   - Wi-Fi + MQTT numa tarefa separada (núcleo 0), para a queda de rede não travar a
 *     aquisição (núcleo 1).
 *   - Telemetria guardada num buffer circular quando a rede cai e reenviada ao reconectar.
 *   - Limites salvos na NVS: sobrevivem a reboot.
 *   - Light sleep depois de INATIVIDADE_S sem movimento. Acorda por timer (lê o DHT11 e
 *     confere movimento) ou pelo pino INT da IMU (detecção de movimento), se ligado.
 *
 * Contrato MQTT (base imrea/grupoA/protese/)
 *   telemetria  (a cada 5 s, sem retain)
 *     {"ts":1763400000,"passadas":42,"cad":96,"temp":31.5,"umid":72.0,"alerta":"ok"}
 *       ts       epoch UTC (s) se o NTP sincronizou; senão, segundos desde o boot
 *       passadas ciclos da perna instrumentada desde o início da sessão
 *       cad      cadência estimada em PASSOS/min = 2 x passadas/min (assume marcha simétrica)
 *       alerta   "ok" | "temp" | "umid"
 *   estado      (retain; ao conectar, a cada 60 s e depois de cada comando)
 *     {"online":true,"bat":87,"vbat":4.91,"rssi":-61,"sessao":true,"repouso":false,
 *      "temp_max":37.0,"umid_max":80.0}
 *     last will no mesmo tópico, com retain: {"online":false}
 *   cmd         (app -> dispositivo)
 *     {"temp_max":36.5}  {"umid_max":85}  {"sessao":"iniciar"}  {"sessao":"encerrar"}
 *     (campos podem vir juntos no mesmo JSON)
 *
 * Bibliotecas: PubSubClient (Nick O'Leary), DHT sensor library + Adafruit Unified Sensor.
 * Placa: ESP32 Dev Module (core 2.x ou 3.x).
 */
#include <WiFi.h>
#include <Wire.h>
#include <PubSubClient.h>
#include <Preferences.h>
#include <DHT.h>
#include <time.h>
#include "esp_sleep.h"
#include "driver/gpio.h"

struct Amostra { uint32_t ts, passadas; uint16_t cad; float temp, umid; uint8_t alerta; };
// ======================= CONFIGURAÇÃO =======================
// Rede (2,4 GHz; hotspot de celular funciona)
const char* WIFI_SSID = "SEU_SSID";
const char* WIFI_PASS = "SUA_SENHA";
const char* MQTT_HOST = "test.mosquitto.org";
constexpr uint16_t MQTT_PORT = 1883;
#define TOPICO_BASE "imrea/grupoA/protese/"

// Pinos (iguais ao esquemático)
constexpr int PIN_SDA = 21, PIN_SCL = 22, PIN_IMU_INT = 27;
constexpr int PIN_DHT = 4, PIN_MOTOR = 25, PIN_VBAT = 34;

// Detecção de passadas (ajustar com a IMU presa na maquete)
constexpr int   EIXO_GIRO     = 0;       // 0 = gx, 1 = gy, 2 = gz
constexpr float SINAL_PICO    = 1.0f;    // -1.0f se o pico do balanço para frente for negativo
constexpr float LIMIAR_DPS    = 100.0f;  // limiar do pico (°/s)
constexpr uint32_t REFRATARIO_MS = 400;  // intervalo mínimo entre passadas
constexpr float FC_FILTRO_HZ  = 5.0f;    // corte do passa-baixa
constexpr uint32_t PASSADA_MAX_MS = 3000;  // acima disso a cadência volta a zero

// Limites padrão do alerta (podem ser trocados pelo app; ficam salvos na NVS)
constexpr float TEMP_MAX_PADRAO = 37.0f;  // °C
constexpr float UMID_MAX_PADRAO = 80.0f;  // %RH
constexpr float HIST_TEMP = 0.5f;          // histerese para desligar o alerta
constexpr float HIST_UMID = 3.0f;

// Bateria (2 x Ni-MH 2,4 V em série)
constexpr float RAZAO_DIVISOR  = 3.0f;
constexpr float FATOR_CORRECAO = 1.00f;    // calibrar com o 07_bateria_mqtt
constexpr float V_CHEIA = 5.6f;
constexpr float V_VAZIA = 4.4f;            // ajustar com o teste de tensão mínima

// Baixo consumo
constexpr bool     USAR_INT_MOVIMENTO = true;   // false se o pino INT da IMU não estiver ligado
constexpr uint32_t INATIVIDADE_S      = 120;    // sem movimento por esse tempo -> light sleep
constexpr float    MOVIMENTO_DPS      = 20.0f;  // |giro| acima disso conta como movimento
constexpr uint32_t SLEEP_TIMER_S      = 10;     // no repouso, acorda a cada X s

// Tempos de rede
constexpr uint32_t PERIODO_TELEMETRIA_MS = 5000;
constexpr uint32_t PERIODO_ESTADO_MS     = 60000;
// ============================================================

constexpr float FS_HZ = 50.0f;
constexpr uint32_t PERIODO_IMU_US = 20000;
constexpr uint8_t MPU = 0x68;
constexpr float GIRO_LSB = 65.5f;   // ±500 °/s

DHT dht(PIN_DHT, DHT11);
Preferences nvs;
WiFiClient net;
PubSubClient mqtt(net);

// ---------- estado compartilhado entre os núcleos (protegido por spinlock) ----------
portMUX_TYPE trava = portMUX_INITIALIZER_UNLOCKED;
struct Compartilhado {
  uint32_t passadas = 0;
  float cadPassos = 0;
  float temp = NAN, umid = NAN;
  uint8_t alerta = 0;            // 0 ok, 1 temp, 2 umid
  bool sessao = true;
  float tempMax = TEMP_MAX_PADRAO, umidMax = UMID_MAX_PADRAO;
  float vbat = 0;
  bool estadoMudou = true;       // pede publicação do estado
  bool zerarContagem = false;    // pedido vindo do app ("iniciar")
} sh;

volatile bool pedidoRepouso = false;   // núcleo 1 -> núcleo 0: desconectar
volatile bool redeParada = false;      // núcleo 0 -> núcleo 1: pode dormir
volatile bool emRepouso = false;

// ---------- variáveis do núcleo 1 (aquisição) ----------
float offsetGiro[3] = {0, 0, 0};
float alfa = 0, giroFilt = 0;
bool acimaLimiar = false;
uint32_t tUltimaPassada = 0, intervaloMedioMs = 0;
uint32_t tUltimoMovimento = 0, tProxDht = 0;

// ======================= IMU =======================
void mpuEscreve(uint8_t reg, uint8_t v) {
  Wire.beginTransmission(MPU); Wire.write(reg); Wire.write(v); Wire.endTransmission();
}
uint8_t mpuLe8(uint8_t reg) {
  Wire.beginTransmission(MPU); Wire.write(reg);
  if (Wire.endTransmission(false) != 0) return 0;
  Wire.requestFrom(MPU, (uint8_t)1);
  return Wire.available() ? Wire.read() : 0;
}
bool leGiro(float g[3]) {
  Wire.beginTransmission(MPU); Wire.write(0x43);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(MPU, (uint8_t)6) != 6) return false;
  for (int i = 0; i < 3; i++) {
    int16_t raw = (Wire.read() << 8) | Wire.read();
    g[i] = raw / GIRO_LSB;
  }
  return true;
}
void mpuInit() {
  mpuEscreve(0x6B, 0x01);  // sai do sleep, clock = PLL do giro X
  mpuEscreve(0x1A, 0x04);  // DLPF ~20 Hz (anti-aliasing para 50 Hz)
  mpuEscreve(0x19, 19);    // 1 kHz / (1 + 19) = 50 Hz
  mpuEscreve(0x1B, 0x08);  // giro ±500 °/s
  mpuEscreve(0x1C, 0x01);  // acel ±2 g, filtro passa-alta 5 Hz (para a detecção de movimento)
  // detecção de movimento no pino INT: ativo em nível alto, travado até ler INT_STATUS
  mpuEscreve(0x1F, 20);    // MOT_THR (~40 mg)
  mpuEscreve(0x20, 1);     // MOT_DUR (1 ms)
  mpuEscreve(0x37, 0x20);  // INT_PIN_CFG: LATCH_INT_EN
  mpuEscreve(0x38, 0x40);  // INT_ENABLE: MOT_EN
}
void calibraGiro() {
  // 2 s parado: média do giro = offset
  float soma[3] = {0, 0, 0}, g[3];
  int n = 0;
  uint32_t t0 = millis();
  while (millis() - t0 < 2000) {
    if (leGiro(g)) { for (int i = 0; i < 3; i++) soma[i] += g[i]; n++; }
    delay(20);
  }
  if (n > 0) for (int i = 0; i < 3; i++) offsetGiro[i] = soma[i] / n;
}

// ======================= DETECÇÃO DE PASSADAS =======================
bool detectaPassada(float giroEixo, uint32_t agora) {
  giroFilt += alfa * (giroEixo - giroFilt);
  float s = SINAL_PICO * giroFilt;
  if (acimaLimiar) {
    if (s < 0.5f * LIMIAR_DPS) acimaLimiar = false;   // histerese: rearma abaixo de 50% do limiar
    return false;
  }
  if (s > LIMIAR_DPS && agora - tUltimaPassada > REFRATARIO_MS) {
    acimaLimiar = true;
    uint32_t intervalo = agora - tUltimaPassada;
    if (tUltimaPassada != 0 && intervalo < PASSADA_MAX_MS) {
      intervaloMedioMs = (intervaloMedioMs == 0) ? intervalo
                         : (uint32_t)(0.7f * intervaloMedioMs + 0.3f * intervalo);
    } else {
      intervaloMedioMs = 0;
    }
    tUltimaPassada = agora;
    return true;
  }
  return false;
}

// ======================= BATERIA =======================
float leVbat() {
  uint32_t soma = 0;
  for (int i = 0; i < 16; i++) soma += analogReadMilliVolts(PIN_VBAT);
  return soma / 16.0f * RAZAO_DIVISOR * FATOR_CORRECAO / 1000.0f;
}
int bateriaPct(float v) {
  float p = (v - V_VAZIA) / (V_CHEIA - V_VAZIA) * 100.0f;
  return (int)constrain(p, 0.0f, 100.0f);
}

// ======================= DHT11 + ALERTA =======================
void tarefaDht(uint32_t agora) {
  if ((int32_t)(agora - tProxDht) < 0) return;
  tProxDht = agora + 2000;
  float t = dht.readTemperature();
  float u = dht.readHumidity();
  float vb = leVbat();
  portENTER_CRITICAL(&trava);
  if (!isnan(t)) sh.temp = t;              // leitura falha: mantém a última válida
  if (!isnan(u)) sh.umid = u;
  sh.vbat = vb;
  // alerta com histerese; temperatura tem prioridade sobre umidade
  uint8_t a = sh.alerta;
  bool tAlta = !isnan(sh.temp) && sh.temp > sh.tempMax;
  bool uAlta = !isnan(sh.umid) && sh.umid > sh.umidMax;
  bool tOk = isnan(sh.temp) || sh.temp < sh.tempMax - HIST_TEMP;
  bool uOk = isnan(sh.umid) || sh.umid < sh.umidMax - HIST_UMID;
  if (tAlta) a = 1;
  else if (uAlta) a = 2;
  else if (tOk && uOk) a = 0;
  sh.alerta = a;
  portEXIT_CRITICAL(&trava);
}

// motor: 300 ms ligado a cada 2 s enquanto houver alerta
void tarefaMotor(uint32_t agora) {
  bool alerta = sh.alerta != 0;   // leitura de 1 byte: atômica, dispensa a trava
  digitalWrite(PIN_MOTOR, (alerta && (agora % 2000) < 300) ? HIGH : LOW);
}

// ======================= JSON simples (sem biblioteca) =======================
bool jsonNumero(const String& s, const char* chave, float& out) {
  int i = s.indexOf(String("\"") + chave + "\"");
  if (i < 0) return false;
  i = s.indexOf(':', i);
  if (i < 0) return false;
  out = s.substring(i + 1).toFloat();
  return true;
}
bool jsonTexto(const String& s, const char* chave, String& out) {
  int i = s.indexOf(String("\"") + chave + "\"");
  if (i < 0) return false;
  i = s.indexOf(':', i);
  int a = s.indexOf('"', i + 1);
  int b = s.indexOf('"', a + 1);
  if (i < 0 || a < 0 || b < 0) return false;
  out = s.substring(a + 1, b);
  return true;
}

// ======================= REDE (núcleo 0) =======================
constexpr int BUF_N = 120;   // 10 min de telemetria a cada 5 s
Amostra buf[BUF_N];
int bufIni = 0, bufQtd = 0;

void bufPush(const Amostra& a) {
  int pos = (bufIni + bufQtd) % BUF_N;
  buf[pos] = a;
  if (bufQtd < BUF_N) bufQtd++;
  else bufIni = (bufIni + 1) % BUF_N;   // cheio: descarta a mais antiga
}

uint32_t agoraTs() {
  time_t t = time(nullptr);
  return (t > 1600000000) ? (uint32_t)t : millis() / 1000;
}

const char* nomeAlerta(uint8_t a) { return a == 1 ? "temp" : (a == 2 ? "umid" : "ok"); }

bool publicaTelemetria(const Amostra& a) {
  char msg[200];
  snprintf(msg, sizeof msg,
           "{\"ts\":%lu,\"passadas\":%lu,\"cad\":%u,\"temp\":%s,\"umid\":%s,\"alerta\":\"%s\"}",
           (unsigned long)a.ts, (unsigned long)a.passadas, a.cad,
           isnan(a.temp) ? "null" : String(a.temp, 1).c_str(),
           isnan(a.umid) ? "null" : String(a.umid, 1).c_str(), nomeAlerta(a.alerta));
  return mqtt.publish(TOPICO_BASE "telemetria", msg);
}

void publicaEstado(bool repouso) {
  portENTER_CRITICAL(&trava);
  float vb = sh.vbat, tm = sh.tempMax, um = sh.umidMax;
  bool ses = sh.sessao;
  sh.estadoMudou = false;
  portEXIT_CRITICAL(&trava);
  char msg[220];
  snprintf(msg, sizeof msg,
           "{\"online\":true,\"bat\":%d,\"vbat\":%.2f,\"rssi\":%d,\"sessao\":%s,\"repouso\":%s,"
           "\"temp_max\":%.1f,\"umid_max\":%.1f}",
           bateriaPct(vb), vb, WiFi.RSSI(), ses ? "true" : "false", repouso ? "true" : "false", tm, um);
  mqtt.publish(TOPICO_BASE "estado", msg, true);
}

void aoReceber(char* topico, byte* payload, unsigned int len) {
  String s;
  for (unsigned int i = 0; i < len; i++) s += (char)payload[i];
  // interpreta fora da trava (String aloca memória)
  float vt, vu;
  String txt;
  bool novoT = jsonNumero(s, "temp_max", vt) && vt >= 20 && vt <= 50;
  bool novoU = jsonNumero(s, "umid_max", vu) && vu >= 20 && vu <= 100;
  bool iniciar = jsonTexto(s, "sessao", txt) && txt == "iniciar";
  bool encerrar = txt == "encerrar";
  portENTER_CRITICAL(&trava);
  if (novoT) sh.tempMax = vt;
  if (novoU) sh.umidMax = vu;
  float tm = sh.tempMax, um = sh.umidMax;
  if (iniciar) { sh.sessao = true; sh.zerarContagem = true; }
  if (encerrar) sh.sessao = false;
  sh.estadoMudou = true;   // confirma o comando republicando o estado
  portEXIT_CRITICAL(&trava);
  nvs.putFloat("temp_max", tm);
  nvs.putFloat("umid_max", um);
}

void tarefaRede(void*) {
  char clientId[32];
  snprintf(clientId, sizeof clientId, "protese-%08lX", (unsigned long)(ESP.getEfuseMac() & 0xFFFFFFFF));
  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  mqtt.setCallback(aoReceber);
  mqtt.setBufferSize(512);
  mqtt.setSocketTimeout(3);
  uint32_t tWifi = 0, tMqtt = 0, tTele = millis(), tEstado = 0;
  bool ntpPedido = false, wifiLigado = false;

  for (;;) {
    uint32_t agora = millis();

    // ----- pedido de repouso vindo do núcleo 1 -----
    if (pedidoRepouso) {
      if (!redeParada) {
        if (mqtt.connected()) { publicaEstado(true); mqtt.loop(); delay(100); mqtt.disconnect(); }
        WiFi.disconnect(true);
        WiFi.mode(WIFI_OFF);
        wifiLigado = false;
        redeParada = true;
      }
      vTaskDelay(pdMS_TO_TICKS(50));
      continue;
    }
    redeParada = false;

    // ----- Wi-Fi (não bloqueante) -----
    if (!wifiLigado) {
      WiFi.mode(WIFI_STA);
      WiFi.setSleep(true);   // modem sleep durante a sessão
      WiFi.begin(WIFI_SSID, WIFI_PASS);
      wifiLigado = true;
      tWifi = agora;
    }
    if (WiFi.status() != WL_CONNECTED) {
      if (agora - tWifi > 15000) { WiFi.disconnect(); WiFi.begin(WIFI_SSID, WIFI_PASS); tWifi = agora; }
    } else {
      if (!ntpPedido) { configTime(0, 0, "pool.ntp.org", "a.st1.ntp.br"); ntpPedido = true; }
      // ----- MQTT -----
      if (!mqtt.connected() && agora - tMqtt > 5000) {
        tMqtt = agora;
        if (mqtt.connect(clientId, TOPICO_BASE "estado", 1, true, "{\"online\":false}")) {
          mqtt.subscribe(TOPICO_BASE "cmd", 1);
          publicaEstado(false);
          tEstado = agora;
        }
      }
    }

    // ----- DHT11 a cada 2 s (aqui no núcleo 0, para não atrasar a IMU) -----
    tarefaDht(agora);

    // ----- telemetria a cada 5 s (publica ou guarda no buffer) -----
    if (agora - tTele >= PERIODO_TELEMETRIA_MS) {
      tTele += PERIODO_TELEMETRIA_MS;
      Amostra a;
      portENTER_CRITICAL(&trava);
      a.passadas = sh.passadas;
      a.cad = (uint16_t)(sh.cadPassos + 0.5f);
      a.temp = sh.temp; a.umid = sh.umid; a.alerta = sh.alerta;
      portEXIT_CRITICAL(&trava);
      a.ts = agoraTs();
      bufPush(a);
    }

    if (mqtt.connected()) {
      mqtt.loop();
      // esvazia o buffer (inclui o que acumulou com a rede fora), no máximo 10 por volta
      for (int k = 0; k < 10 && bufQtd > 0; k++) {
        if (!publicaTelemetria(buf[bufIni])) break;
        bufIni = (bufIni + 1) % BUF_N;
        bufQtd--;
        mqtt.loop();
      }
      portENTER_CRITICAL(&trava);
      bool mudou = sh.estadoMudou;
      portEXIT_CRITICAL(&trava);
      if (mudou || agora - tEstado >= PERIODO_ESTADO_MS) { publicaEstado(false); tEstado = agora; }
    }
    vTaskDelay(pdMS_TO_TICKS(20));
  }
}

// ======================= REPOUSO (light sleep) =======================
bool movimentoAgora() {
  // confere movimento por ~200 ms
  float g[3];
  for (int i = 0; i < 10; i++) {
    if (leGiro(g)) {
      float m = fabsf(g[0] - offsetGiro[0]) + fabsf(g[1] - offsetGiro[1]) + fabsf(g[2] - offsetGiro[2]);
      if (m > MOVIMENTO_DPS) return true;
    }
    delay(20);
  }
  return false;
}

void repouso() {
  pedidoRepouso = true;
  uint32_t t0 = millis();
  while (!redeParada && millis() - t0 < 3000) delay(10);   // espera a rede desconectar
  emRepouso = true;
  digitalWrite(PIN_MOTOR, LOW);
  Serial.println("[repouso] entrando em light sleep");
  Serial.flush();

  for (;;) {
    mpuLe8(0x3A);   // limpa o INT travado da IMU
    esp_sleep_enable_timer_wakeup((uint64_t)SLEEP_TIMER_S * 1000000ULL);
    if (USAR_INT_MOVIMENTO) {
      gpio_wakeup_enable((gpio_num_t)PIN_IMU_INT, GPIO_INTR_HIGH_LEVEL);
      esp_sleep_enable_gpio_wakeup();
    }
    esp_light_sleep_start();
    esp_sleep_wakeup_cause_t causa = esp_sleep_get_wakeup_cause();
    if (USAR_INT_MOVIMENTO) gpio_wakeup_disable((gpio_num_t)PIN_IMU_INT);

    if (causa == ESP_SLEEP_WAKEUP_GPIO) break;          // a IMU detectou movimento
    if (movimentoAgora()) break;                        // conferência por timer
    tProxDht = millis();
    tarefaDht(millis());                                // alerta continua valendo no repouso
    portENTER_CRITICAL(&trava);
    bool alerta = sh.alerta != 0;
    portEXIT_CRITICAL(&trava);
    if (alerta) break;                                  // com alerta, fica acordado
  }
  esp_sleep_disable_wakeup_source(ESP_SLEEP_WAKEUP_ALL);
  emRepouso = false;
  pedidoRepouso = false;   // libera a rede para reconectar
  tUltimoMovimento = millis();
  tUltimaPassada = 0;
  intervaloMedioMs = 0;
  Serial.println("[repouso] acordou");
}

// ======================= SETUP / LOOP (núcleo 1) =======================
void setup() {
  Serial.begin(115200);
  pinMode(PIN_MOTOR, OUTPUT);
  digitalWrite(PIN_MOTOR, LOW);
  pinMode(PIN_IMU_INT, INPUT_PULLDOWN);   // sem a IMU ligada no INT, o pino fica em 0

  nvs.begin("protese", false);
  sh.tempMax = nvs.getFloat("temp_max", TEMP_MAX_PADRAO);
  sh.umidMax = nvs.getFloat("umid_max", UMID_MAX_PADRAO);

  Wire.begin(PIN_SDA, PIN_SCL);
  Wire.setClock(100000);
  mpuInit();
  dht.begin();

  alfa = 1.0f - expf(-2.0f * PI * FC_FILTRO_HZ / FS_HZ);   // ≈ 0,47
  Serial.println("Calibrando o giroscópio: deixe a maquete parada por 2 s...");
  calibraGiro();

  // 1 pulso curto no motor = pronto
  digitalWrite(PIN_MOTOR, HIGH); delay(150); digitalWrite(PIN_MOTOR, LOW);

  tUltimoMovimento = millis();
  tProxDht = millis();
  xTaskCreatePinnedToCore(tarefaRede, "rede", 8192, nullptr, 1, nullptr, 0);
}

void loop() {
  static uint32_t proxImu = micros();
  uint32_t agora = millis();

  tarefaMotor(agora);

  if ((int32_t)(micros() - proxImu) < 0) return;
  proxImu += PERIODO_IMU_US;

  float g[3];
  if (!leGiro(g)) return;
  float giroEixo = g[EIXO_GIRO] - offsetGiro[EIXO_GIRO];
  bool evento = detectaPassada(giroEixo, agora);

  float mov = fabsf(g[0] - offsetGiro[0]) + fabsf(g[1] - offsetGiro[1]) + fabsf(g[2] - offsetGiro[2]);
  if (mov > MOVIMENTO_DPS) tUltimoMovimento = agora;

  portENTER_CRITICAL(&trava);
  if (sh.zerarContagem) { sh.passadas = 0; sh.zerarContagem = false; }
  if (evento && sh.sessao) sh.passadas++;
  bool parado = tUltimaPassada == 0 || agora - tUltimaPassada > PASSADA_MAX_MS;
  sh.cadPassos = (parado || intervaloMedioMs == 0) ? 0 : 2.0f * 60000.0f / intervaloMedioMs;
  bool alerta = sh.alerta != 0;
  uint32_t passadas = sh.passadas;
  portEXIT_CRITICAL(&trava);

  if (evento) Serial.printf("[%lu ms] passada %lu\n", (unsigned long)agora, (unsigned long)passadas);

  // sem movimento por INATIVIDADE_S e sem alerta -> light sleep
  if (!alerta && agora - tUltimoMovimento > INATIVIDADE_S * 1000UL) {
    repouso();
    proxImu = micros();
  }
}
