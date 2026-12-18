# Smart Recycling Station — Arduino optical waste sorter

**🌐 Language:** **English** · [Română](README.ro.md)

> Full technical documentation (in Romanian): [`docs/Statie-Inteligenta-de-Reciclare.pdf`](docs/Statie-Inteligenta-de-Reciclare.pdf).

A working scale model of an automated waste-sorting station, built around an **Arduino UNO R3**.
Objects placed on a rotating disc are **detected** with an ultrasonic sensor, **classified optically**
by measuring how much light passes through them (transparent plastic vs. opaque cardboard), and
**sorted** by a servo arm that pushes the plastic into a bin. Status and statistics are shown on a
16×2 LCD, and every classified item is streamed to the PC as **CSV over serial**.

*Project for the **Microprocessor Design** course (Proiectarea cu Micro-Procesoare), Technical University of Cluj-Napoca, Faculty of Automation and Computer Science, 2026.*

<p align="center">
  <img src="media/gifs/sortare-plastic.gif" alt="A transparent cap is detected, scanned and pushed off the disc by the servo arm" width="300">
  &nbsp;&nbsp;
  <img src="media/gifs/carton-opac.gif" alt="An opaque block is scanned, classified as cardboard and stays on the disc" width="300">
</p>
<p align="center">
  <b>Left:</b> transparent plastic → servo pushes it into the bin &nbsp;·&nbsp;
  <b>Right:</b> opaque object → classified as cardboard, left on the disc
</p>

---

## Highlights

- **Non-blocking state machine** — the stepper advances one step per `loop()` iteration, so the disc keeps turning while the system measures distance, scans and actuates the servo.
- **Ambient-light-compensated optical scan** — each scan reads the LDR twice (LED off, then LED on) and uses the difference, so classification does not depend on room lighting.
- **Self-calibrating** — at power-up the empty tunnel is measured and every object's transmission is expressed as a **percentage of that baseline**; a warning is shown if the LED is too weak for the LDR.
- **Position tracking by step counting** — after detection the disc moves a fixed number of steps to bring the object into the tunnel, then to the servo, so the arm fires exactly when the object arrives.
- **Data logging** — one CSV line per item over serial (9600 baud), ready for Excel / Data Streamer.

## Photos

| Top view of the model | Running (LCD: `P: 5  C: 1`) |
|:---:|:---:|
| <img src="media/photos/macheta-vedere-sus.jpg" width="380"> | <img src="media/photos/macheta-functionare.jpg" width="380"> |
| **Opaque object — 12 % transmission** | **Transparent object — 56 % transmission** |
| <img src="media/photos/lcd-carton.jpg" width="380"> | <img src="media/photos/lcd-plastic.jpg" width="380"> |

Full-resolution demo videos: [plastic sorting](media/videos/sortare-plastic.mp4) · [opaque object](media/videos/carton-opac.mp4) · [disc rotation](media/videos/rotatie-disc.mp4)

## How it works

```
 HC-SR04 ───────►┌──────────────┐────► ULN2003 ──► 28BYJ-48 stepper ──► rotating disc
 (detection)     │              │
 LED + LDR ─────►│   Arduino    │────► SG90 servo ──► sorting arm ──► bin
 (optical scan)  │   UNO R3     │
                 │              │────► LCD 1602 (status, statistics)
                 │              │────► active buzzer (audio feedback)
                 └──────────────┘────► Serial 9600 (CSV to PC)
```

1. The disc rotates continuously (10 RPM). The HC-SR04 detects an object closer than **5 cm**.
2. The disc continues **250 steps** to bring the object into the optical tunnel (LED ↔ LDR).
3. The LDR is read with the LED **off** (ambient) and then **on**; transmission is computed against the empty-tunnel baseline.
4. Above **50 %** → *Plastic/Glass* (short beep); otherwise → *Cardboard/Opaque* (long beep). The result goes to the LCD and to serial.
5. After another **1000 steps** the object reaches the servo; if it is plastic, the arm swings out and pushes it into the bin.
6. The arm returns to rest and the disc keeps turning.

### Classification

```
signal        = light_with_LED_on − ambient_light      (clamped at 0)
transmission% = 100 × signal / empty_tunnel_signal
plastic       ⇔ transmission% > 50
```

Each LDR reading is the average of 10 samples taken over ~50 ms to filter out mains-powered light flicker.

### State machine

| State | Action | Next |
|---|---|---|
| `RUNNING` | step the disc; every 50 ms measure distance | object < 5 cm → `TO_TUNNEL` |
| `TO_TUNNEL` | move `STEPS_TO_TUNNEL` steps | → `SCAN_AMBIENT` |
| `SCAN_AMBIENT` | after 100 ms, read LDR with LED off, then turn LED on | → `SCAN_LIT` |
| `SCAN_LIT` | after 300 ms, read LDR, classify, display, log, beep | → `TO_SERVO` |
| `TO_SERVO` | move `STEPS_TO_SERVO + STEPS_PAST_SERVO` steps; push if plastic | → `RUNNING` |

## Hardware

| Component | Qty | Role |
|---|:---:|---|
| Arduino UNO R3 | 1 | controller |
| 28BYJ-48 stepper (2048 steps/rev) + ULN2003 driver | 1 | rotating disc |
| SG90 servo | 1 | sorting arm |
| HC-SR04 ultrasonic sensor | 1 | object detection |
| LED (white/blue) + 220 Ω | 1 | scanner light source |
| LDR + 10 kΩ (voltage divider) | 1 | light measurement |
| LCD 1602 + 10 kΩ potentiometer + 220 Ω | 1 | display (4-bit mode) |
| Active buzzer | 1 | audio feedback |
| Breadboard, jumper wires, cardboard, transparent disc | — | build |

### Wiring

<p align="center"><img src="docs/schema-electrica.png" alt="Electrical schematic" width="640"></p>

| Function | Component | Arduino pin |
|---|---|---|
| Disc rotation | ULN2003 IN1, IN2, IN3, IN4 | D8, D9, D10, D13 |
| Sorting | SG90 signal | A2 |
| Detection | HC-SR04 Trig / Echo | A3 / A4 |
| Scan light | LED via 220 Ω | A1 |
| Light sensor | LDR divider midpoint | A0 |
| Audio | active buzzer (+) | A5 |
| Display | LCD RS, E, D4–D7 | D12, D11, D5, D4, D3, D2 |

> The stepper is declared as `Stepper(2048, 8, 10, 9, 13)` — that is the coil firing order the library needs for the 28BYJ-48; the physical wiring stays IN1→D8, IN2→D9, IN3→D10, IN4→D13.

## Getting started

1. Open [`script_recycle/script_recycle.ino`](script_recycle/script_recycle.ino) in the **Arduino IDE** (board: *Arduino Uno*). It only uses the built-in `Servo`, `LiquidCrystal` and `Stepper` libraries.
2. Upload, keeping the **tunnel empty** during the 3-second calibration shown on the LCD.
3. Place objects on the disc one at a time. Open the Serial Monitor at **9600 baud** to see the CSV log:

```
Timp(ms),Tip_Material,Ambient,LED_aprins,Transmisie_%,Plastic_Total,Carton_Total,Total_Deseuri
12345,Plastic/Sticla,310,820,64,1,0,1
```

### Tunable parameters

| Constant | Value | Meaning |
|---|---|---|
| `distanceThreshold` | 5 cm | detection distance |
| `STEPS_TO_TUNNEL` | 250 | steps from detection to the tunnel |
| `STEPS_TO_SERVO` | 1000 | steps from scan to the servo |
| `STEPS_PAST_SERVO` | 150 | steps with the arm open (must be > 0) |
| `SERVO_REST` / `SERVO_PUSH` | 0° / 180° | arm positions |
| `TRANSMISSION_LIMIT` | 0.50 | transparency threshold |
| `MIN_BASELINE` | 40 | minimum usable LED→LDR signal |

Step counts depend on the physical layout: `steps = angle / 360 × 2048`. To calibrate the threshold, pass 5–10 opaque and 5–10 transparent objects and set `TRANSMISSION_LIMIT` halfway between the highest opaque and lowest transparent reading.

## Challenges solved

- **Servo fired at the wrong place** — the first version stopped the disc on detection, so the object was never in the tunnel. Fixed by tracking the object with step counts from detection → tunnel → servo.
- **Opaque objects classified as plastic** — light leaked around the object and room light was close to a fixed threshold. Fixed with ambient subtraction, percentage-of-baseline transmission, narrow black tubes around LED/LDR and a matte black tunnel.
- **Repeated beeps** — the buzzer was called every iteration of a state; now it fires once per classification.
- **Hardware constraints** — split breadboard power rails were bridged, and the limited female–male jumpers were reserved for the driver and the scanner.

## Limitations & future work

- One object at a time is tracked between the scanner and the servo (a queue of pending items would allow several).
- Only plastic is ejected; a fixed deflector or a second servo could send cardboard to a second bin.
- Calibration runs at every power-up — a recalibration button and EEPROM storage would help.
- A third material class would need an extra sensor (e.g. a colour sensor) and a second actuator.

## Repository structure

```
├── README.md / README.ro.md            # this page (English / Romanian)
├── script_recycle/script_recycle.ino   # Arduino firmware
├── docs/
│   ├── Statie-Inteligenta-de-Reciclare.pdf   # full technical documentation (RO)
│   ├── Statie-Inteligenta-de-Reciclare.docx
│   └── schema-electrica.png                  # electrical schematic
└── media/
    ├── gifs/      # demo animations used in this README
    ├── photos/    # photos of the model
    └── videos/    # demo videos (MP4)
```

## Author

**Marius Furdui** — Computer Science student, Technical University of Cluj-Napoca
