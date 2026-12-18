# Stație Inteligentă de Reciclare — sortare optică cu Arduino

**🌐 Limbă:** [English](README.md) · **Română**

> Documentația tehnică completă este în [`docs/Statie-Inteligenta-de-Reciclare.pdf`](docs/Statie-Inteligenta-de-Reciclare.pdf).

Machetă funcțională a unei stații automate de sortare a deșeurilor, construită în jurul unei plăci
**Arduino UNO R3**. Obiectele așezate pe un disc rotativ sunt **detectate** cu un senzor ultrasonic,
**clasificate optic** după cantitatea de lumină care trece prin ele (plastic transparent sau carton opac)
și **sortate** de un braț acționat de servomotor, care împinge plasticul într-un coș. Starea și
statisticile apar pe un LCD 16×2, iar fiecare obiect clasificat este trimis către PC ca **linie CSV pe
portul serial**.

*Proiect la disciplina **Proiectarea cu Micro-Procesoare**, Universitatea Tehnică din Cluj-Napoca, Facultatea de Automatică și Calculatoare, 2026.*

<p align="center">
  <img src="media/gifs/sortare-plastic.gif" alt="Un dop transparent este detectat, scanat și împins de pe disc de brațul servomotorului" width="300">
  &nbsp;&nbsp;
  <img src="media/gifs/carton-opac.gif" alt="Un obiect opac este scanat, clasificat drept carton și rămâne pe disc" width="300">
</p>
<p align="center">
  <b>Stânga:</b> plastic transparent → servomotorul îl împinge în coș &nbsp;·&nbsp;
  <b>Dreapta:</b> obiect opac → clasificat drept carton, rămâne pe disc
</p>

---

## Puncte cheie

- **Mașină de stări neblocantă** — motorul pas cu pas avansează un pas la fiecare trecere prin `loop()`, deci discul se rotește în continuare cât timp sistemul măsoară distanța, scanează și acționează servomotorul.
- **Scanare optică cu compensarea luminii ambientale** — LDR-ul este citit de două ori (LED stins, apoi aprins) și se folosește diferența, așa că rezultatul nu depinde de lumina din cameră.
- **Autocalibrare** — la pornire se măsoară tunelul gol, iar transmisia fiecărui obiect se exprimă ca **procent din această bază**; dacă LED-ul e prea slab pentru LDR, apare un avertisment.
- **Urmărirea poziției prin numărarea pașilor** — după detecție, discul avansează un număr fix de pași până în tunel și apoi până la servomotor, astfel încât brațul acționează exact când ajunge obiectul.
- **Înregistrarea datelor** — o linie CSV pentru fiecare obiect, pe serial (9600 baud), gata de importat în Excel / Data Streamer.

## Fotografii

| Macheta văzută de sus | În funcționare (LCD: `P: 5  C: 1`) |
|:---:|:---:|
| <img src="media/photos/macheta-vedere-sus.jpg" width="380"> | <img src="media/photos/macheta-functionare.jpg" width="380"> |
| **Obiect opac — transmisie 12 %** | **Obiect transparent — transmisie 56 %** |
| <img src="media/photos/lcd-carton.jpg" width="380"> | <img src="media/photos/lcd-plastic.jpg" width="380"> |

Videoclipuri demonstrative: [sortare plastic](media/videos/sortare-plastic.mp4) · [obiect opac](media/videos/carton-opac.mp4) · [rotația discului](media/videos/rotatie-disc.mp4)

## Cum funcționează

```
 HC-SR04 ───────►┌──────────────┐────► ULN2003 ──► motor pas cu pas 28BYJ-48 ──► disc
 (detecție)      │              │
 LED + LDR ─────►│   Arduino    │────► servo SG90 ──► braț de sortare ──► coș
 (scanare)       │   UNO R3     │
                 │              │────► LCD 1602 (stare, statistici)
                 │              │────► buzzer activ (semnal sonor)
                 └──────────────┘────► Serial 9600 (date CSV către PC)
```

1. Discul se rotește continuu (10 rot/min). Senzorul HC-SR04 detectează un obiect aflat la mai puțin de **5 cm**.
2. Discul mai avansează **250 de pași**, până când obiectul ajunge în tunelul optic (LED ↔ LDR).
3. LDR-ul se citește cu LED-ul **stins** (lumină ambientală), apoi **aprins**; transmisia se calculează față de baza tunelului gol.
4. Peste **50 %** → *Plastic/Sticlă* (bip scurt); altfel → *Carton/Opac* (bip lung). Rezultatul apare pe LCD și pe serial.
5. După încă **1000 de pași** obiectul ajunge la servomotor; dacă este plastic, brațul se deschide și îl împinge în coș.
6. Brațul revine în repaus, iar discul își continuă rotația.

### Clasificarea

```
semnal       = lumină_cu_LED_aprins − lumină_ambientală   (minim 0)
transmisie%  = 100 × semnal / semnal_tunel_gol
plastic      ⇔ transmisie% > 50
```

Fiecare citire a LDR-ului este media a 10 măsurători făcute pe aproximativ 50 ms, ca să se elimine pâlpâirea luminii alimentate de la rețea.

### Mașina de stări

| Stare | Ce face | Trece în |
|---|---|---|
| `RUNNING` | rotește discul; la fiecare 50 ms măsoară distanța | obiect < 5 cm → `TO_TUNNEL` |
| `TO_TUNNEL` | avansează `STEPS_TO_TUNNEL` pași | → `SCAN_AMBIENT` |
| `SCAN_AMBIENT` | după 100 ms citește LDR-ul cu LED stins, apoi aprinde LED-ul | → `SCAN_LIT` |
| `SCAN_LIT` | după 300 ms citește LDR-ul, clasifică, afișează, trimite pe serial, emite bipul | → `TO_SERVO` |
| `TO_SERVO` | avansează `STEPS_TO_SERVO + STEPS_PAST_SERVO` pași; împinge obiectul dacă e plastic | → `RUNNING` |

## Hardware

| Componentă | Cant. | Rol |
|---|:---:|---|
| Arduino UNO R3 | 1 | unitatea de control |
| Motor pas cu pas 28BYJ-48 (2048 pași/rotație) + driver ULN2003 | 1 | rotirea discului |
| Servomotor SG90 | 1 | brațul de sortare |
| Senzor ultrasonic HC-SR04 | 1 | detecția obiectelor |
| LED (alb/albastru) + 220 Ω | 1 | sursa de lumină a scannerului |
| Fotorezistor (LDR) + 10 kΩ (divizor) | 1 | măsurarea luminii |
| LCD 1602 + potențiometru 10 kΩ + 220 Ω | 1 | afișaj (mod pe 4 biți) |
| Buzzer activ | 1 | semnal sonor |
| Breadboard, fire, carton, disc transparent | — | macheta |

### Conexiuni

<p align="center"><img src="docs/schema-electrica.png" alt="Schema electrică" width="640"></p>

| Funcție | Componentă | Pin Arduino |
|---|---|---|
| Rotația discului | ULN2003 IN1, IN2, IN3, IN4 | D8, D9, D10, D13 |
| Sortare | SG90, semnal | A2 |
| Detecție | HC-SR04 Trig / Echo | A3 / A4 |
| Lumina scannerului | LED prin 220 Ω | A1 |
| Senzor de lumină | nodul comun al divizorului LDR | A0 |
| Semnalizare | buzzer activ (+) | A5 |
| Afișaj | LCD RS, E, D4–D7 | D12, D11, D5, D4, D3, D2 |

> În cod motorul este declarat `Stepper(2048, 8, 10, 9, 13)` — aceasta e ordinea în care biblioteca trebuie să comande bobinele motorului 28BYJ-48; conexiunile fizice rămân IN1→D8, IN2→D9, IN3→D10, IN4→D13.

## Punere în funcțiune

1. Deschide [`script_recycle/script_recycle.ino`](script_recycle/script_recycle.ino) în **Arduino IDE** (placa: *Arduino Uno*). Se folosesc doar bibliotecile incluse `Servo`, `LiquidCrystal` și `Stepper`.
2. Încarcă programul și lasă **tunelul gol** în cele 3 secunde de calibrare afișate pe LCD.
3. Așază obiectele pe disc pe rând. Deschide Serial Monitor la **9600 baud** pentru jurnalul CSV:

```
Timp(ms),Tip_Material,Ambient,LED_aprins,Transmisie_%,Plastic_Total,Carton_Total,Total_Deseuri
12345,Plastic/Sticla,310,820,64,1,0,1
```

### Parametri reglabili

| Constantă | Valoare | Semnificație |
|---|---|---|
| `distanceThreshold` | 5 cm | distanța de detecție |
| `STEPS_TO_TUNNEL` | 250 | pași de la detecție până în tunel |
| `STEPS_TO_SERVO` | 1000 | pași de la scanare până la servomotor |
| `STEPS_PAST_SERVO` | 150 | pași cu brațul deschis (trebuie > 0) |
| `SERVO_REST` / `SERVO_PUSH` | 0° / 180° | pozițiile brațului |
| `TRANSMISSION_LIMIT` | 0,50 | pragul de transparență |
| `MIN_BASELINE` | 40 | semnalul minim utilizabil LED→LDR |

Numărul de pași depinde de macheta construită: `pași = unghi / 360 × 2048`. Pentru pragul de transparență se trec 5–10 obiecte opace și 5–10 transparente, iar `TRANSMISSION_LIMIT` se pune la mijloc între cea mai mare valoare a celor opace și cea mai mică a celor transparente.

## Probleme rezolvate

- **Servomotorul acționa în locul greșit** — prima versiune oprea discul la detecție, deci obiectul nu ajungea niciodată în tunel. Soluția: urmărirea obiectului prin numărarea pașilor, de la detecție la tunel și apoi la servomotor.
- **Obiecte opace clasificate drept plastic** — lumina ocolea obiectul, iar lumina camerei era aproape de un prag fix. Soluția: scăderea luminii ambientale, transmisia ca procent din bază, tuburi negre înguste în jurul LED-ului și LDR-ului și un tunel negru mat.
- **Bipuri repetate** — buzzerul era apelat la fiecare iterație a unei stări; acum sună o singură dată, la clasificare.
- **Constrângeri hardware** — șinele de alimentare întrerupte ale breadboard-ului au fost unite, iar firele mamă–tată, puține, au fost păstrate pentru driver și scanner.

## Limitări și dezvoltări viitoare

- Între scanner și servomotor este urmărit un singur obiect o dată (o coadă de obiecte ar permite mai multe).
- Doar plasticul este evacuat; un deflector fix sau un al doilea servomotor ar putea trimite cartonul într-un al doilea coș.
- Calibrarea se face la fiecare pornire — un buton de recalibrare și salvarea în EEPROM ar ajuta.
- O a treia categorie de material ar necesita un senzor suplimentar (de exemplu de culoare) și încă un actuator.

## Structura repository-ului

```
├── README.md / README.ro.md            # această pagină (engleză / română)
├── script_recycle/script_recycle.ino   # programul Arduino
├── docs/
│   ├── Statie-Inteligenta-de-Reciclare.pdf   # documentația tehnică completă (RO)
│   ├── Statie-Inteligenta-de-Reciclare.docx
│   └── schema-electrica.png                  # schema electrică
└── media/
    ├── gifs/      # animațiile din acest README
    ├── photos/    # fotografii ale machetei
    └── videos/    # videoclipuri demonstrative (MP4)
```

## Autor

**Marius Furdui** — student la Calculatoare, Universitatea Tehnică din Cluj-Napoca
