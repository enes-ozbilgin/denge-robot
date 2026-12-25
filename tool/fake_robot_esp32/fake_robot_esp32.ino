// Sahte robot (ESP32 + Arduino): CDTP89 telemetrisini BLE'den 5 Hz yayınlar.
// Robot hazır olmadan uygulamayı denemek için (GRno: "eldiven için alınan ESP32
// ile sahte telemetri"). Aynı zamanda gerçek robot yazılımı için sözleşme örneği.
// Sözleşme: GRno §3.1.3 ve cdtp79_app/SPEC.md.
// Kart: herhangi bir ESP32 (Arduino IDE → "ESP32 Dev Module"). Ek kütüphane gerekmez.
//
// Gerçek robot yazılımına taşınması gereken 3 nokta:
//  (1) BLEDevice::setMTU(517) — yoksa MTU 23 kalır, 20 bayttan uzun satır KESİLİR.
//  (2) Her JSON satırı '\n' ile biter.
//  (3) Telefon kopunca reklam yeniden başlatılır — yoksa telefon tekrar bağlanamaz.

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>

#define SERVICE_UUID "6e400001-b5a3-f393-e0a9-e50e24dcca9e"  // Nordic UART
#define TX_UUID "6e400003-b5a3-f393-e0a9-e50e24dcca9e"       // robot -> telefon (notify)

BLEServer *server;
BLECharacteristic *tx;
volatile bool connected = false;
bool wasConnected = false;
uint32_t seq = 0;

class ServerEvents : public BLEServerCallbacks {
  void onConnect(BLEServer *) override { connected = true; }
  void onDisconnect(BLEServer *) override { connected = false; }
};

void setup() {
  Serial.begin(115200);
  BLEDevice::init("CDTP89-ROBOT");
  BLEDevice::setMTU(517);  // (1)
  server = BLEDevice::createServer();
  server->setCallbacks(new ServerEvents());
  BLEService *service = server->createService(SERVICE_UUID);
  tx = service->createCharacteristic(TX_UUID, BLECharacteristic::PROPERTY_NOTIFY);
  tx->addDescriptor(new BLE2902());
  service->start();
  BLEAdvertising *adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SERVICE_UUID);
  adv->setScanResponse(true);  // ad + 128 bit UUID tek reklama (31 bayt) sığmaz
  BLEDevice::startAdvertising();
  Serial.println("Yayinda: CDTP89-ROBOT");
}

void loop() {
  delay(200);  // 5 Hz (GRno hedefi; şart >= 1 Hz)
  seq++;       // bağlı değilken de sayar: kopmada kaçan paketler telefonda "kayıp" görünür
  if (!connected) {
    if (wasConnected) {  // (3)
      delay(300);
      server->startAdvertising();
      wasConnected = false;
      Serial.println("Telefon ayrildi, yeniden yayinda");
    }
    return;
  }
  wasConnected = true;

  float t = millis() / 1000.0f;
  bool charging = ((int)(t / 20)) % 2 == 1;  // 20 s'de bir şarja girip çıkar
  char line[220];
  int n = snprintf(line, sizeof line,
                   "{\"t\":%lu,\"seq\":%lu,\"pitch\":%.2f,\"yaw\":%.1f,\"bat_v\":%.2f,"
                   "\"bat_pct\":%d,\"chg\":%d,\"docked\":%d,\"mode\":\"%s\",\"cmd\":\"DUR\"}\n",  // (2)
                   (unsigned long)millis(), (unsigned long)seq, 4 * sin(t * 1.2f),
                   fmod(t * 10, 360), 11.62, 78, (int)charging, (int)charging,
                   charging ? "DOCK" : "DENGE");
  tx->setValue((uint8_t *)line, n);
  tx->notify();
}
