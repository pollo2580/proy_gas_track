#include <Wire.h>
#include <Adafruit_SSD1306.h>

#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 64
#define OLED_RESET -1

#define SDA_PIN 23
#define SCL_PIN 22

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, OLED_RESET);

void setup() {
  Serial.begin(115200);

  // Inicializa el bus I2C en el ESP32
  Wire.begin(SDA_PIN, SCL_PIN);

  // Intentar ambas direcciones I2C comunes (0x3C y 0x3D)
  if (!display.begin(SSD1306_SWITCHCAPVCC, 0x3C)) {
    Serial.println("Error con 0x3C, probando 0x3D...");
    if (!display.begin(SSD1306_SWITCHCAPVCC, 0x3D)) {
      Serial.println("Error: no se detecta la pantalla OLED en 0x3C ni 0x3D");
      while (true) {
        delay(100);
      }
    }
  }

  Serial.println("OLED inicializada en ESP32!");
  display.clearDisplay();
  display.setTextSize(2); // Cambia a 2, 3 o más según el espacio disponible
  display.setTextColor(SSD1306_WHITE);
  display.setCursor(0, 0);
  display.println("NIVEL GAS \n8765");
  display.display();
}

void loop() {
}