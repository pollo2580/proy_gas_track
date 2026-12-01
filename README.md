
## Proyecto Gas Track
## INTRODUCCIÓN
Las fugas de gas LP o gas natural en el hogar representan un riesgo grave de incendio, explosión o intoxicación, especialmente cuando ocurren en zonas poco ventiladas o pasan inadvertidas. Para prevenir estos accidentes con electrónica accesible y automatización, este proyecto desarrolla un sistema de detección y control de gas basado en un microcontrolador ESP32 y cuatro sensores MQ-2 distribuidos para ampliar la cobertura de monitoreo.

El sistema cuenta con control de arranque y paro para habilitar o detener el circuito de manera segura. Cuando cualquiera de los sensores MQ-2 detecta una concentración de gas superior al umbral permitido, el ESP32 activa un buzzer de alerta sonora —junto con indicadores visuales y etapas de potencia como MOSFETs—, cierra una válvula para cortar el suministro y enciende un ventilador para ayudar a disipar el gas acumulado.

Además de ofrecer una solución preventiva de bajo costo, este proyecto integra sensado múltiple, actuación automática y programación en una aplicación práctica que fortalece el diseño, el análisis y la resolución de problemas de seguridad.


## MARCO TEÓRICO.
 Riesgos por fugas de gas y detección tempranaLas fugas de gases combustibles —como gas LP o gas natural— y de gases tóxicos representan un riesgo crítico tanto en entornos domésticos como industriales debido a la posibilidad de explosiones, incendios e intoxicaciones, especialmente en espacios cerrados o poco ventilados. La detección temprana permite activar medidas preventivas antes de que la concentración alcance umbrales peligrosos.2. Sensores de gas y modelo MQ-2Los detectores de gas identifican variaciones en la composición del aire mediante principios físicos o químicos (electroquímicos, catalíticos, infrarrojos o semiconductores). Los sensores de la serie MQ, y en particular el MQ-2, emplean un elemento semiconductor sensible al gas (habitualmente dióxido de estaño) cuya resistencia eléctrica varía al entrar en contacto con gases combustibles y humo, generando una señal eléctrica interpretable por un controlador.En la evaluación y operación de estos sensores son clave tres parámetros:Sensibilidad: Capacidad para detectar bajas concentraciones del gas objetivo.Selectividad: Capacidad de responder al gas de interés frente a otros gases presentes.Tiempo de respuesta: Rapidez con la que la salida del sensor cambia ante una variación de concentración.Asimismo, la calibración periódica y el control de factores ambientales (temperatura, humedad y ventilación) son indispensables para evitar falsas alarmas o lecturas deficientes.3. Control con ESP32, etapas de actuación y monitoreo IoTEl ESP32 (Espressif Systems) actúa como unidad principal de procesamiento y control gracias a sus entradas/salidas digitales y analógicas, bajo consumo y conectividad WiFi/Bluetooth integrada. En sistemas de seguridad, procesa las señales de los sensores para ejecutar respuestas automáticas —como activar alarmas sonoras o visuales, cerrar válvulas de corte y encender extractores o ventiladores— además de habilitar el monitoreo remoto mediante plataformas IoT.4. Normativa de referenciaEn materia de seguridad contra incendios, atmósferas explosivas y control de agentes químicos, suelen considerarse marcos de referencia como NOM-002-STPS-2010, NOM-010-STPS-2014, NFPA 72 y IEC 60079, según el alcance y tipo de instalación.


## Objetivo General
Desarrollar un sistema detector y controlador de fugas de gas doméstico basado en el microcontrolador ESP32 y cuatro sensores MQ-2, con control de arranque y paro, para monitorear el ambiente, emitir alertas visuales y sonoras mediante un buzzer e indicadores LED, cerrar una válvula y activar un ventilador de forma automática ante concentraciones peligrosas de gas, con el fin de prevenir incendios, explosiones e intoxicaciones mediante una solución económica y funcional.
## Objetivo Específico 
Diseñar e integrar un circuito de detección con cuatro sensores MQ-2 para ampliar el área de monitoreo de gases combustibles.

Implementar el microcontrolador ESP32 como unidad central de control y procesamiento de señales.

Incorporar un control de arranque y paro para habilitar o detener la operación del circuito de manera segura.

Programar el ESP32 para evaluar las lecturas de los sensores y activar las respuestas de seguridad en el orden requerido.

Integrar un buzzer y LEDs indicadores para generar alertas sonoras y visuales de estado y alarma.

Accionar una válvula para cortar el suministro de gas y un ventilador para favorecer la ventilación al detectar una fuga, empleando etapas de potencia adecuadas (como MOSFETs).

Realizar pruebas de calibración, sensibilidad y respuesta para validar la confiabilidad del sistema.

Aplicar conocimientos de electrónica, control y programación en un prototipo de bajo costo aplicable a entornos domésticos.

## Requerimentos
- Python 3
- ESP32
- Librerias usadas: <br>
 #include <WiFi.h> <br>
#include <WebServer.h> <br> 
#include <Wire.h> <br>
#include <Adafruit_GFX.h> <br>
#include <Adafruit_SSD1306.h> <br>
#include <Adafruit_NeoPixel.h> <br>
#include <esp_system.h> <br>
#include <Preferences.h> <br>

## Descripción

GasTrack es un proyecto tecnológico orientado a reducir los riesgos de incendios, explosiones e intoxicaciones ocasionados por fugas de gas en entornos domésticos. A través del uso de microcontroladores (ESP32) y sensores de gas (MQ-2), desarrollamos un sistema automatizado con control de arranque y paro que detecta concentraciones peligrosas, emite alertas visuales y sonoras mediante buzzer, cierra el suministro con una válvula y activa un ventilador de disipación de manera oportuna.














## Bibliografía 
https://uelectronics.com/producto/electrovalvula-2w-1-pulgada/ <br>
https://uelectronics.com/producto/display-oled-azul-y-blanco-128x64-0-96-i2c-ssd1315/ <br>
https://uelectronics.com/producto/mq2-detector-de-gas-lp-butano-hidrogeno/ <br>
https://uelectronics.com/producto/tira-neopixel-ws2812-5050-rgb-led/ <br>
https://uelectronics.com/producto/4n35-optoacoplador-dip-6/ <br>
