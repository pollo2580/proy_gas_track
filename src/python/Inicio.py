#include <WiFi.h>
#include <WebServer.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <Adafruit_NeoPixel.h>
#include <esp_system.h>
#include <Preferences.h>

// PROTOTIPO DE BANCO AISLADO. Nunca conectar a una instalacion de Gas LP.
const char* SSID = "iPhone Ernesto";
const char* PASSWORD = "alexander11";
// Cambiar a true SOLO para ensayos sin comb  ustible, con cargas de prueba.
constexpr bool BENCH_OUTPUTS = false;
constexpr bool BUTTON_ACTIVE_HIGH = true; // Configuracion verificada en V0.2.
constexpr int PIXELS = 8; // confirmar cantidad fisica
constexpr int X_PINS[6] = {25,26,27,14,13,12};
constexpr int Y_PINS[3] = {21,18,4}; // valvula, ventilador, buzzer
constexpr int MQ_PINS[4] = {32,33,34,35};
constexpr int RGB_PIN = 19, SDA_PIN = 23, SCL_PIN = 22;
// Solo interfaz experimental, RX 36 si esta expuesto. No conectar 5 V al ESP32.
constexpr bool LEVEL_UART_ENABLED = false;
constexpr int LEVEL_RX = 36;
constexpr uint32_t WARMUP_MS = 120000, CONFIRM_MS = 5000, RECOVERY_MS = 5000;
constexpr int ALERT_ADC = 1800, SAFE_ADC = 1400; // valores didacticos no calibrados
bool X[6] = {}, previousX[6] = {}, rawX[6] = {}, armed[6] = {};
uint32_t changedX[6] = {};
bool Y[3] = {}, M[4] = {}; // general, peticion valvula, peticion ventilador, latch emergencia
uint16_t mq[4] = {};
float filtered[4] = {};
uint32_t bootAt, lastSample, lastDisplay, lastSerial, highAt, safeAt;
bool sampled = false, timingHigh = false, timingSafe = false, alert = false;
bool oledOk = false, storeOk = false;
bool levelValid = false;
uint32_t levelAt = 0;
int levelChannels[3] = {};
char levelBuffer[24]; size_t levelLen = 0; bool levelOverflow = false;
Adafruit_SSD1306 display(128,64,&Wire,-1);
Adafruit_NeoPixel pixels(PIXELS, RGB_PIN, NEO_GRB + NEO_KHZ800);
Preferences preferences;
WebServer server(80);
String key;
uint32_t sequence = 0;

bool pressed(int i) { return digitalRead(X_PINS[i]) == (BUTTON_ACTIVE_HIGH ? HIGH : LOW); }
bool ready() { return sampled && millis()-bootAt >= WARMUP_MS; }
int peak() { int p=0; for(int i=0;i<4;i++) p=max(p,(int)mq[i]); return p; }
const char* stateName() {
  if (M[3]) return "EMERGENCIA";
  if (!storeOk) return "FALLO";
  if (!ready()) return "INICIALIZANDO";
  if (alert) return "ALERTA";
  return M[0] ? "NORMAL" : "PARO";
}
void persistLatch(bool value) {
  if (storeOk && preferences.putBool("latch",value) != 1) storeOk=false;
}
void latch() {
  if (!M[3]) { M[3]=true; persistLatch(true); }
  M[0]=false; M[1]=false; M[2]=false;
}
bool canReset() { return M[3] && storeOk && ready() && timingSafe && millis()-safeAt>=RECOVERY_MS; }
bool resetLatch() {
  if (!canReset()) return false;
  persistLatch(false);
  if (!storeOk) return false;
  M[3]=false; M[0]=false; M[1]=false; M[2]=false;
  alert=false; timingHigh=false; return true;
}
void sampleSensors() {
  for(int i=0;i<4;i++) {
    uint32_t sum=0; for(int j=0;j<8;j++) sum+=analogRead(MQ_PINS[i]);
    float v=sum/8.0f;
    filtered[i]=sampled ? .15f*v+.85f*filtered[i] : v;
    mq[i]=(uint16_t)(filtered[i]+.5f);
  }
  sampled=true;
  uint32_t now=millis();
  int p=peak();
  if (!ready()) { timingHigh=false; timingSafe=false; return; }
  if (p>=SAFE_ADC) M[1]=false; // nueva orden obligatoria tras cierre por lectura
  if (p>=ALERT_ADC) {
    alert=true; M[1]=false;
    if (!timingHigh) { highAt=now; timingHigh=true; }
    if(now-highAt>=CONFIRM_MS) latch();
  } else { timingHigh=false; if(p<SAFE_ADC) alert=false; }
  if(p<SAFE_ADC) { if(!timingSafe) { timingSafe=true; safeAt=now; } }
  else timingSafe=false;
}
void applyOutputs() {
  // Y representa orden logica; no hay realimentacion de posicion/velocidad.
  Y[0]=storeOk && ready() && M[0] && M[1] && !M[3] && !alert && peak()<SAFE_ADC;
  Y[1]=M[3] || (storeOk && M[0] && M[2]);
  Y[2]=M[3] || !storeOk;
  for(int i=0;i<3;i++) digitalWrite(Y_PINS[i],BENCH_OUTPUTS && Y[i] ? HIGH:LOW);
}
void stopGeneral() { M[0]=false; M[1]=false; M[2]=false; }
bool command(const String& c) {
  if(c=="general_off") { stopGeneral(); return true; }
  if(c=="valve_off") { M[1]=false; return true; }
  if(c=="fan_off") { if(M[3]) return false; M[2]=false; return true; }
  if(c=="reset") { if(pressed(1)) return false; return resetLatch(); }
  if(pressed(1) || !storeOk || !ready() || M[3] || alert || peak()>=SAFE_ADC) return false;
  if(c=="general_on") { M[0]=true; return true; }
  if(c=="valve_on" && M[0] && !pressed(3)) { M[1]=true; return true; }
  if(c=="fan_on" && M[0] && !pressed(5)) { M[2]=true; return true; }
  return false;
}
void buttons() {
  uint32_t now=millis();
  bool edges[6]={};
  for(int i=0;i<6;i++) {
    bool v=pressed(i);
    if(v!=rawX[i]) { rawX[i]=v; changedX[i]=now; }
    if(now-changedX[i]>=30) X[i]=v;
    if(!v && !X[i]) armed[i]=true;
    if(X[i] && !previousX[i] && armed[i]) { edges[i]=true; armed[i]=false; }
    previousX[i]=X[i];
  }
  // Paros sin esperar antirrebote. Un arranque mantenido no se reejecuta.
  if(pressed(1)) stopGeneral();
  if(pressed(3)) M[1]=false;
  if(pressed(5)) M[2]=false;
  if(!pressed(1)) {
    if(edges[0] && pressed(0)) command("general_on");
    if(edges[2] && !pressed(3)) command("valve_on");
    if(edges[4] && !pressed(5)) command("fan_on");
  }
  applyOutputs();
}
void levelInput() {
  if(!LEVEL_UART_ENABLED) return;
  // Contrato propuesto: L,0,1,1 + salto de linea; 0/1 son estados experimentales.
  // No se infiere porcentaje ni se usa para seguridad.
  for(int n=0;n<64 && Serial2.available();n++) {
    char c=Serial2.read();
    if(c=='\r') continue;
    if(c=='\n') {
      levelBuffer[levelLen]='\0';
      if(!levelOverflow && levelLen==7 && levelBuffer[0]=='L' && levelBuffer[1]==',' && levelBuffer[3]==',' && levelBuffer[5]==',' && (levelBuffer[2]=='0'||levelBuffer[2]=='1') && (levelBuffer[4]=='0'||levelBuffer[4]=='1') && (levelBuffer[6]=='0'||levelBuffer[6]=='1')) {
        for(int i=0;i<3;i++) levelChannels[i]=levelBuffer[2+i*2]-'0';
        levelAt=millis(); levelValid=true;
      } else levelValid=false;
      levelLen=0; levelOverflow=false;
    } else if(levelLen<sizeof(levelBuffer)-1) levelBuffer[levelLen++]=c;
    else levelOverflow=true;
  }
  if(millis()-levelAt>3000) levelValid=false;
}
void showRgb() {
  uint32_t now=millis(); uint32_t color=0;
  if(M[3] || !storeOk) color=(now/250)%2 ? pixels.Color(255,0,0):0;
  else if(!ready()) color=pixels.Color(0,0,150);
  else if(alert) color=(now/500)%2 ? pixels.Color(255,90,0):0;
  else if(M[0]) color=pixels.Color(0,180,0);
  else color=pixels.Color(0,0,45);
  pixels.fill(color); pixels.show();
}
void drawScreen() {
  if(!oledOk) return;
  display.clearDisplay(); display.setTextColor(SSD1306_WHITE); display.setTextWrap(false);
  display.setTextSize(2); display.setCursor(16,0); display.print("GASTRACK");
  display.drawFastHLine(0,17,128,SSD1306_WHITE); display.setTextSize(1);
  display.setCursor(2,21); display.print(stateName());
  if((millis()/4000)%2==0) {
    for(int i=0;i<4;i++) { display.setCursor(2+(i%2)*64,32+(i/2)*10); display.printf("S%d:%u",i+1,(unsigned)mq[i]); }
    display.setCursor(2,54); display.print("ADC NO CALIBRADO");
  } else {
    display.setCursor(2,32); display.printf("V:%s F:%s",Y[0]?"ON":"OFF",Y[1]?"ON":"OFF");
    display.setCursor(2,42); display.print(BENCH_OUTPUTS?"SALIDAS BANCO":"SALIDAS VIRTUALES");
    display.setCursor(2,54); display.print(levelValid?"NIVEL: EXPERIMENTAL":"NIVEL: SIN DATOS");
  }
  display.display();
}
bool originAllowed() { String o=server.header("Origin"); return !o.length() || o.startsWith("http://localhost:") || o.startsWith("http://127.0.0.1:"); }
void headers() {
  String o=server.header("Origin"); if(o.length() && originAllowed()) server.sendHeader("Access-Control-Allow-Origin",o);
  server.sendHeader("Vary","Origin"); server.sendHeader("Access-Control-Allow-Methods","GET, POST, OPTIONS");
  server.sendHeader("Access-Control-Allow-Headers","X-Bench-Key, Content-Type");
  server.sendHeader("Access-Control-Allow-Private-Network","true"); server.sendHeader("Cache-Control","no-store");
}
bool authorized() { if(!originAllowed() || server.header("X-Bench-Key")!=key) { headers(); server.send(403,"application/json","{\"error\":\"forbidden\"}"); return false; } return true; }
void statusResponse(int code=200) {
  headers(); String j; j.reserve(600);
  j="{\"mode\":\"bench\",\"version\":\"0.4\",\"state\":\""; j+=stateName(); j+="\"";
  const char* names[]={"general","valve","fan","buzzer","oled","outputsEnabled","canReset","ready"};
  bool vals[]={M[0],Y[0],Y[1],Y[2],oledOk,BENCH_OUTPUTS,canReset(),ready()};
  for(int i=0;i<8;i++) { j+=",\"";j+=names[i];j+="\":";j+=vals[i]?"true":"false"; }
  j+=",\"mq2\":["; for(int i=0;i<4;i++){if(i)j+=",";j+=String(mq[i]);} j+="]";
  j+=",\"buttons\":["; for(int i=0;i<6;i++){if(i)j+=",";j+=pressed(i)?"true":"false";} j+="]";
  j+=",\"levelChannels\":"; if(levelValid){j+="[";for(int i=0;i<3;i++){if(i)j+=",";j+=String(levelChannels[i]);}j+="]";}else j+="null";
  j+=",\"levelPercent\":null,\"uptimeMs\":";j+=String(millis()-bootAt);
  j+=",\"sequence\":";j+=String(++sequence);
  j+=",\"rssi\":";j+=String(WiFi.RSSI()); j+="}";
  server.send(code,"application/json",j);
}
void options(){headers();server.send(originAllowed()?204:403,"text/plain","");}
void setup() {
  Serial.begin(115200); bootAt=millis();
  Serial.println("INICIANDO GASTRACK V0.4");
  for(int i=0;i<3;i++){pinMode(Y_PINS[i],OUTPUT);digitalWrite(Y_PINS[i],LOW);}
  for(int i=0;i<6;i++) pinMode(X_PINS[i],BUTTON_ACTIVE_HIGH?INPUT_PULLDOWN:INPUT_PULLUP);
  storeOk=preferences.begin("gastrack04",false);
  if(storeOk) M[3]=preferences.getBool("latch",false);
  Serial.println("GASTRACK V0.4 BANCO SIN GAS");
  analogReadResolution(12); for(int i=0;i<4;i++){pinMode(MQ_PINS[i],INPUT);analogSetPinAttenuation(MQ_PINS[i],ADC_11db);}
  pixels.begin();pixels.setBrightness(64);pixels.clear();pixels.show();
  Wire.begin(SDA_PIN,SCL_PIN);Wire.setClock(100000);
  const uint8_t addresses[]={0x3C,0x3D};
  for(uint8_t addr: addresses) { Wire.beginTransmission(addr);if(Wire.endTransmission()==0 && display.begin(SSD1306_SWITCHCAPVCC,addr,true,false)){oledOk=true;Serial.printf("OLED DETECTADA 0x%02X\n",addr);break;} }
  if(!oledOk)Serial.println("OLED NO DETECTADA");
  if(LEVEL_UART_ENABLED) Serial2.begin(115200,SERIAL_8N1,LEVEL_RX,-1);
  char buf[17];snprintf(buf,sizeof(buf),"%08lx%08lx",(unsigned long)esp_random(),(unsigned long)esp_random());key=buf;
  Serial.println("CLAVE BANCO: "+key);
  const char* hdrs[]={"Origin","X-Bench-Key"};server.collectHeaders(hdrs,2);
  server.on("/status",HTTP_GET,[]{if(authorized()){buttons();statusResponse();}});
  server.on("/status",HTTP_OPTIONS,options);server.on("/command",HTTP_OPTIONS,options);
  server.on("/command",HTTP_POST,[]{if(!authorized())return;buttons();bool ok=command(server.arg("command"));buttons();statusResponse(ok?200:409);});
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.setAutoReconnect(true);
  WiFi.begin(SSID, PASSWORD);
  server.begin();
}
void loop() {
  buttons();
  uint32_t now=millis();
  if(!sampled||now-lastSample>=200){lastSample=now;sampleSensors();applyOutputs();}
  levelInput();
  static bool wasConnected=false;bool connected=WiFi.status()==WL_CONNECTED;
  if(connected&&!wasConnected){Serial.print("IP ESP32: ");Serial.println(WiFi.localIP());Serial.println("CLAVE BANCO: "+key);}wasConnected=connected;
  if(connected)server.handleClient();buttons();
  if(now-lastDisplay>=250){lastDisplay=now;showRgb();drawScreen();}
  if(now-lastSerial>=1000){lastSerial=now;Serial.printf("%s | MQ2: %u %u %u %u | Y: %d%d%d\n",stateName(),(unsigned)mq[0],(unsigned)mq[1],(unsigned)mq[2],(unsigned)mq[3],Y[0],Y[1],Y[2]);}
}
