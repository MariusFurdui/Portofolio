#include <Servo.h>
#include <LiquidCrystal.h>
#include <Stepper.h>

#define PIN_SERVO A2
#define PIN_TRIG A3
#define PIN_ECHO A4
#define PIN_LED_SCAN A1
#define PIN_LDR A0
#define PIN_BUZZER A5

const int stepsPerRevolution = 2048;
Stepper myStepper(stepsPerRevolution, 8, 10, 9, 13);
LiquidCrystal lcd(12, 11, 5, 4, 3, 2);
Servo sortServo;

const int STEPS_TO_TUNNEL  = 250;
const int STEPS_TO_SERVO   = 1000;
const int STEPS_PAST_SERVO = 150;

const int SERVO_REST = 0;
const int SERVO_PUSH = 180;

const float TRANSMISSION_LIMIT = 0.50;
const int MIN_BASELINE = 40;
const long ambientSettle = 100;
const long settleTime = 300;

enum State { RUNNING, TO_TUNNEL, SCAN_AMBIENT, SCAN_LIT, TO_SERVO };
State systemState = RUNNING;

unsigned long previousMillis = 0;
unsigned long stateTimer = 0;
int stepsLeft = 0;

const int distanceThreshold = 5;

int baselineSignal = 0;
int ambientValue = 0;
bool pendingPlastic = false;

int countPlastic = 0;
int countCarton = 0;
int totalItems = 0;
String lastItemType = "";

long getDistance();
int readLdr();
void updateLCD(String rand1, String rand2);
void logToExcel(unsigned long timestamp, String type, int ambient, int lit, int percent);
void beep(int duration);

void setup() {
  Serial.begin(9600);
  Serial.println("Timp(ms),Tip_Material,Ambient,LED_aprins,Transmisie_%,Plastic_Total,Carton_Total,Total_Deseuri");

  pinMode(PIN_TRIG, OUTPUT);
  pinMode(PIN_ECHO, INPUT);
  pinMode(PIN_LED_SCAN, OUTPUT);
  pinMode(PIN_BUZZER, OUTPUT);
  digitalWrite(PIN_LED_SCAN, LOW);
  digitalWrite(PIN_BUZZER, LOW);

  sortServo.attach(PIN_SERVO);
  sortServo.write(SERVO_REST);

  myStepper.setSpeed(10);

  lcd.begin(16, 2);
  updateLCD("Calibrare tunel", "Tunel GOL! 3s");
  delay(3000);

  digitalWrite(PIN_LED_SCAN, LOW);
  delay(300);
  int ambient = readLdr();
  digitalWrite(PIN_LED_SCAN, HIGH);
  delay(500);
  int lit = readLdr();
  digitalWrite(PIN_LED_SCAN, LOW);
  baselineSignal = lit - ambient;
  if (baselineSignal < 1) baselineSignal = 1;

  Serial.print("Calibrare: ambient=");
  Serial.print(ambient);
  Serial.print(" led=");
  Serial.print(lit);
  Serial.print(" baza=");
  Serial.println(baselineSignal);

  if (baselineSignal < MIN_BASELINE) {
    updateLCD("LED slab pt LDR", "Baza:" + String(baselineSignal));
    delay(3000);
  } else {
    updateLCD("Baza tunel:" + String(baselineSignal), "A:" + String(ambient) + " L:" + String(lit));
    delay(2000);
  }
  updateLCD("Asteptare...", "");
}

void loop() {
  unsigned long currentMillis = millis();

  switch (systemState) {

    case RUNNING:
      myStepper.step(1);

      if (currentMillis - previousMillis >= 50) {
        previousMillis = currentMillis;
        long distance = getDistance();

        if (distance > 0 && distance < distanceThreshold) {
          stepsLeft = STEPS_TO_TUNNEL;
          systemState = TO_TUNNEL;
          updateLCD("Obiect detectat", "Merge la scanner");
        }
      }
      break;

    case TO_TUNNEL:
      myStepper.step(1);
      stepsLeft--;
      if (stepsLeft <= 0) {
        digitalWrite(PIN_LED_SCAN, LOW);
        stateTimer = currentMillis;
        systemState = SCAN_AMBIENT;
        updateLCD("Scanare...", "");
      }
      break;

    case SCAN_AMBIENT:
      if (currentMillis - stateTimer >= ambientSettle) {
        ambientValue = readLdr();
        digitalWrite(PIN_LED_SCAN, HIGH);
        stateTimer = currentMillis;
        systemState = SCAN_LIT;
      }
      break;

    case SCAN_LIT:
      if (currentMillis - stateTimer >= settleTime) {
        int litValue = readLdr();
        digitalWrite(PIN_LED_SCAN, LOW);

        int signal = litValue - ambientValue;
        if (signal < 0) signal = 0;
        int percent = (int)(100L * signal / baselineSignal);

        bool isPlastic = (percent > (int)(TRANSMISSION_LIMIT * 100));
        if (isPlastic) {
          lastItemType = "Plastic/Sticla";
          countPlastic++;
        } else {
          lastItemType = "Carton/Opac";
          countCarton++;
        }
        totalItems++;

        updateLCD(lastItemType, "Trans:" + String(percent) + "% T:" + String(totalItems));
        logToExcel(currentMillis, lastItemType, ambientValue, litValue, percent);

        pendingPlastic = isPlastic;
        if (isPlastic) {
          beep(100);
        } else {
          sortServo.write(SERVO_REST);
          beep(300);
        }

        stepsLeft = STEPS_TO_SERVO + STEPS_PAST_SERVO;
        systemState = TO_SERVO;
      }
      break;

    case TO_SERVO:
      myStepper.step(1);
      stepsLeft--;
      if (pendingPlastic && stepsLeft == STEPS_PAST_SERVO) {
        sortServo.write(SERVO_PUSH);
      }
      if (stepsLeft <= 0) {
        sortServo.write(SERVO_REST);
        updateLCD("P: " + String(countPlastic) + "  C: " + String(countCarton), "Rulare banda...");
        systemState = RUNNING;
      }
      break;
  }
}

long getDistance() {
  digitalWrite(PIN_TRIG, LOW);
  delayMicroseconds(2);
  digitalWrite(PIN_TRIG, HIGH);
  delayMicroseconds(10);
  digitalWrite(PIN_TRIG, LOW);

  long duration = pulseIn(PIN_ECHO, HIGH, 30000);
  if (duration == 0) return 999;
  return duration * 0.034 / 2;
}

int readLdr() {
  long sum = 0;
  for (int i = 0; i < 10; i++) {
    sum += analogRead(PIN_LDR);
    delay(5);
  }
  return sum / 10;
}

void updateLCD(String rand1, String rand2) {
  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print(rand1);
  lcd.setCursor(0, 1);
  lcd.print(rand2);
}

void logToExcel(unsigned long timestamp, String type, int ambient, int lit, int percent) {
  Serial.print(timestamp);
  Serial.print(",");
  Serial.print(type);
  Serial.print(",");
  Serial.print(ambient);
  Serial.print(",");
  Serial.print(lit);
  Serial.print(",");
  Serial.print(percent);
  Serial.print(",");
  Serial.print(countPlastic);
  Serial.print(",");
  Serial.print(countCarton);
  Serial.print(",");
  Serial.println(totalItems);
}

void beep(int duration) {
  digitalWrite(PIN_BUZZER, HIGH);
  delay(duration);
  digitalWrite(PIN_BUZZER, LOW);
}
