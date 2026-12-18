# Unitate aritmetică în virgulă mobilă IEEE 754 pe FPGA (Zynq / Zybo Z7-10)

**🌐 Limbă:** [English](README.md) · **Română**

> Documentația tehnică completă: [`docs/Documentatie.pdf`](docs/Documentatie.pdf).

O **unitate în virgulă mobilă IEEE 754 de simplă precizie (32 de biți), scrisă în VHDL** și pusă în
partea de logică programabilă (PL) a unui SoC **Zynq-7000**, pe placa Digilent Zybo Z7-10. Face
**adunare, scădere, înmulțire și împărțire**, cu normalizare completă, **toate cele patru moduri de
rotunjire IEEE 754** pe baza biților Guard/Round/Sticky și tratarea cazurilor speciale (±0, ±∞, NaN,
împărțire la zero, overflow, underflow). Procesorul ARM Cortex-A9 o comandă prin AXI GPIO, iar o
aplicație C bare-metal verifică fiecare rezultat **bit cu bit față de FPU-ul hardware al procesorului ARM**.

*Proiect la disciplina **Structura Sistemelor de Calcul**, Universitatea Tehnică din Cluj-Napoca, Facultatea de Automatică și Calculatoare, 2026.*

<p align="center"><img src="media/architecture.png" alt="Arhitectura sistemului: procesorul ARM scrie operanzii și comanda prin AXI GPIO către fpu_core din FPGA și citește rezultatul și indicatorii" width="820"></p>

## Rezultate pe scurt

| | |
|---|---|
| **Simulare** | 42 de teste în testbench — **0 erori** |
| **Pe placă** | 12 teste dirijate (toate modurile de rotunjire și toți indicatorii) — toate corecte |
| **Verificare aleatoare** | **16 000** de operații aleatoare comparate cu FPU-ul ARM (4 operații × 4 moduri de rotunjire) — **0 diferențe** |
| **Resurse** | nucleul: 776 LUT-uri, 283 de bistabile, 2 blocuri DSP (tot designul: 9,5 % din LUT-uri) |
| **Timp** | 50 MHz, WNS +8,374 ns (frecvență maximă ≈ 86 MHz) |
| **Latență** | adunare 6 cicluri (120 ns), înmulțire 5 cicluri (100 ns), împărțire ≈ 32 de cicluri (640 ns), cazuri speciale 2 cicluri |

## Proiectare

### Mașina de stări

<p align="center"><img src="media/fsm.png" alt="Mașina de stări a nucleului fpu_core: IDLE, ALIGN, EXECUTE, DIVIDE, NORMALIZE, ROUND, DONE" width="780"></p>

| Stare | Rol |
|---|---|
| `IDLE` | așteaptă `start`, salvează operanzii și rezolvă direct cazurile speciale |
| `ALIGN` | aliniază mantisele la adunare/scădere și păstrează biții G, R, S |
| `EXECUTE` | adună/scade mantisele, le înmulțește în **blocuri DSP** sau pregătește împărțirea |
| `DIVIDE` | împărțire restoring, câte un bit al câtului pe ciclu (27 de cicluri) |
| `NORMALIZE` | **detector de zerouri (LZD)** + deplasator: normalizează într-un singur ciclu |
| `ROUND` | aplică modul de rotunjire, verifică overflow/underflow și scrie rezultatul |
| `DONE` | activează `ready` și așteaptă ca procesorul să coboare `start` |

Toate operațiile își pun rezultatul brut în același registru de 48 de biți, deci normalizarea și rotunjirea sunt comune.

### Modurile de rotunjire

| Mod | Regula | Se adaugă 1 la mantisă dacă |
|---|---|---|
| RNE (implicit) | la cel mai apropiat; la egalitate, spre par | `G · (R + S + LSB)` |
| RTZ | spre zero (trunchiere) | niciodată |
| RUP | spre +∞ | număr pozitiv și `(G + R + S)` |
| RDN | spre −∞ | număr negativ și `(G + R + S)` |

### Interfața cu procesorul (AXI GPIO)

| Registru | Direcție | Conținut |
|---|---|---|
| `axi_gpio_a`, `axi_gpio_b` | ARM → FPGA | operanzii A și B (32 de biți) |
| `axi_gpio_ctrl` | ARM → FPGA | `start` (bit 0), operația (biții 2..1: ADD/SUB/MUL/DIV), rotunjirea (biții 4..3: RNE/RTZ/RUP/RDN) |
| `axi_gpio_result` | FPGA → ARM | rezultatul (32 de biți) |
| `axi_gpio_status` | FPGA → ARM | `ready` (bit 0) și indicatorii NaN / împărțire la zero / overflow / underflow (biții 1–4) |

<p align="center"><img src="media/block-design.png" alt="Block Design-ul din Vivado cu sistemul de procesare Zynq, cinci blocuri AXI GPIO și fpu_core" width="820"></p>

### Alegeri de proiectare

| Problemă | Variante | Alegere |
|---|---|---|
| Structura nucleului | combinațional / pipeline / mașină de stări | **mașină de stări** — simplă și ușor de controlat din software |
| Împărțirea | combinațională / iterativă | **iterativă, 1 bit pe ciclu** — puține resurse |
| Normalizarea | deplasare 1 bit pe ciclu / LZD | **LZD** — un singur ciclu, indiferent de rezultat |
| Numere denormalizate | suport complet / flush-to-zero | **flush-to-zero** — mult mai simplu |
| Legătura cu procesorul | IP AXI propriu / AXI GPIO | **AXI GPIO** — ușor de configurat și de testat |

## Verificare

| Testbench în Vivado — 42 de teste, 0 erori | Test aleator pe placă — 16 000 de operații, 0 diferențe |
|:---:|:---:|
| <img src="media/simulation.png" width="420"> | <img src="media/random-test.png" width="420"> |

Testele dirijate de pe placă includ `22 / 7 = 0x40492492`, `1 / 3` în RNE/RTZ/RUP (`…AB` / `…AA` / `…AB`), `−1 / 3` în RDN, `5 / 0 → +∞` (împărțire la zero), `0 / 0 → NaN`, `10³⁸ × 10¹⁰ → +∞` (overflow) și `10⁻³⁰ / 10¹⁰ → 0` (underflow).

### Comparație de timp hardware–software

<p align="center"><img src="media/timing.png" alt="Timpul mediu al unei operații: FPU propriu prin AXI GPIO aproximativ 3 µs față de FPU-ul ARM aproximativ 65 ns" width="620"></p>

| Operație | FPU propriu (prin AXI GPIO) | FPU ARM |
|---|:---:|:---:|
| ADD / SUB / MUL | 3060 ns | 63–68 ns |
| DIV | 3510 ns | 63 ns |

O citire AXI GPIO durează 420 ns, iar o scriere 450 ns; o operație are nevoie de 4 scrieri și 3 citiri = **3060 ns, exact timpul măsurat**. Deci aproape tot timpul se pierde în comunicație — nucleul calculează în doar 100–120 ns (640 ns la împărțire). Un IP AXI propriu sau DMA ar elimina cea mai mare parte din această întârziere.

## Rulare

Instrumente: **AMD Vivado 2024.1**, **AMD Vitis 2024.1**, placa Digilent Zybo Z7-10, un terminal serial la 115200 baud.

1. În Vivado se adaugă [`fpu_core.vhd`](hw/fpu_hardware/fpu_hardware.srcs/sources_1/new/fpu_core.vhd), testbench-ul, [`constraints.xdc`](hw/fpu_hardware/fpu_hardware.srcs/constrs_1/new/constraints.xdc) și block design-ul, se generează bitstream-ul și se exportă XSA — sau se folosește direct [`design_1_wrapper.xsa`](hw/fpu_hardware/design_1_wrapper.xsa).
2. În Vitis se creează o platformă din `.xsa` și o aplicație cu [`sw/fpu_test_app/src/main.c`](sw/fpu_test_app/src/main.c).
3. Se deschide terminalul serial și se rulează aplicația pe placă: afișează testele dirijate, comparația aleatoare și măsurătorile de timp.

## Probleme întâlnite

- Programul cobora `start` înainte să citească `ready`, ceea ce producea „Timeout” — rezolvat ținând `start` activ până la `ready`.
- Constantele pentru RUP/RDN erau inversate între C și VHDL.
- Primul test de underflow folosea 10⁻³⁸, un număr denormalizat tratat direct ca zero — înlocuit cu 10⁻³⁰ / 10¹⁰.

**Dezvoltări viitoare:** interfață AXI proprie sau DMA (mai puține accese pe magistrală per operație), nucleu în pipeline, suport pentru numere denormalizate, dublă precizie.

## Structura

```
├── hw/fpu_hardware/
│   ├── fpu_hardware.srcs/sources_1/new/fpu_core.vhd    # nucleul FPU
│   ├── fpu_hardware.srcs/sim_1/new/fpu_core_tb.vhd     # testbench cu 42 de teste
│   ├── fpu_hardware.srcs/constrs_1/new/constraints.xdc
│   ├── fpu_hardware.srcs/sources_1/bd/design_1/design_1.bd
│   └── design_1_wrapper.xsa                            # hardware-ul exportat
├── sw/fpu_test_app/src/main.c                          # aplicația de test și benchmark pe ARM
├── docs/          # raportul final (PDF/DOCX), analiza cerințelor, roadmap
└── media/         # figurile din acest README
```

## Autor

**Marius Furdui** — student la Calculatoare, Universitatea Tehnică din Cluj-Napoca
