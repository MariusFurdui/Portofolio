# Procesor MIPS32 în VHDL: ciclu unic și pipeline cu 5 etaje

**🌐 Limbă:** [English](README.md) · **Română**

> Documentația completă: [ciclu unic](docs/Documentatie-MIPS-ciclu-unic.pdf) · [pipeline](docs/Documentatie-MIPS-pipeline.pdf).

Două implementări ale unui **procesor MIPS pe 32 de biți, scrise în VHDL** și rulate pe placa FPGA **Digilent Nexys A7**:

| | [Ciclu unic](single-cycle/src) | [Pipeline cu 5 etaje](pipeline/src) |
|---|---|---|
| Calea de date | IFetch → ID → EX → MEM → WB într-un singur ciclu de ceas | etajele IF / ID / EX / MEM / WB, separate prin 4 registre de pipeline |
| Programul de test | numără elementele impare și pozitive dintr-un vector | aceeași problemă: numără elementele pozitive **și** impare |
| Rezultat | `2`, scris în `RAM[0]` | `3`, scris în `RAM[0]`; programul se oprește la `PC = 0x7C` |

Pe placă, un buton cu debouncing (MPG) avansează procesorul câte o instrucțiune, iar switch-urile aleg ce valoare internă apare pe afișajul cu 7 segmente (instrucțiunea, PC+4, RD1, RD2, imediatul, rezultatul ALU, data din memorie, data scrisă înapoi).

*Proiect la disciplina **Arhitectura Calculatoarelor**, Universitatea Tehnică din Cluj-Napoca, Facultatea de Automatică și Calculatoare, 2026.*

## Setul de instrucțiuni

| Tip | Instrucțiuni |
|---|---|
| Tip R | `add`, `sub`, `and`, `or`, `xor`, `slt`, `sll`, `srl` |
| Tip I | `addi`, `andi`, `lw`, `sw`, `beq`, `bne` |
| Tip J | `j` |

Unitatea de control ([`UC.vhd`](single-cycle/src/UC.vhd)) generează `RegDst`, `ExtOp`, `ALUSrc`, `Branch`, `Jump`, `MemWrite`, `MemtoReg`, `RegWrite` și `ALUOp`; tabelul complet al semnalelor de control este în documentație.

## Procesorul pe ciclu unic

<p align="center"><img src="media/single-cycle-rtl.png" alt="Schema RTL din Vivado a procesorului MIPS pe ciclu unic" width="820"></p>

| Unitate | Rol |
|---|---|
| `IFetch` | memoria ROM de instrucțiuni, registrul PC, PC+4, alegerea adresei de salt |
| `ID` | blocul de 32 de registre pe 32 de biți, extensia cu semn/zero a imediatului |
| `EX` | ALU și adresa de salt `PC+4 + (imm << 2)` |
| `MEM` | memoria RAM de date, 64 × 32 de biți |
| `UC` | unitatea de control |
| `MPG`, `SSD` | debouncing pentru buton și afișajul cu 7 segmente |

Trasarea execuției programului de test, verificată pas cu pas pe placă:

<p align="center"><img src="media/single-cycle-trace.png" alt="Trasarea execuției: pentru fiecare instrucțiune, valorile PC+4, RD1, RD2, imediat, rezultat ALU, date din memorie și data scrisă" width="900"></p>

## Procesorul pipeline cu 5 etaje

<p align="center"><img src="media/pipeline-diagram.png" alt="Diagrama pipeline: instrucțiunile trec prin IF, ID, EX, MEM și WB în ciclurile de ceas C1–C15" width="900"></p>

Etajele sunt separate prin patru registre de pipeline:

| Registru | Lățime | Conținut |
|---|:---:|---|
| IF/ID | 64 de biți | instrucțiunea, PC+4 |
| ID/EX | 147 de biți | 9 semnale de control, PC+4, RD1, RD2, imediatul extins, rt, rd |
| EX/MEM | 106 biți | 5 semnale de control, adresa de salt, Zero, rezultatul ALU, RD2, registrul destinație |
| MEM/WB | 71 de biți | 2 semnale de control, data din memorie, rezultatul ALU, registrul destinație |

<p align="center"><img src="media/pipeline-registers.png" alt="Organizarea pe biți a registrelor IF/ID, ID/EX, EX/MEM și MEM/WB" width="820"></p>

### Tratarea hazardurilor

| Hazard | Soluție |
|---|---|
| **Structural** (citire și scriere în registre în același ciclu) | scrierea în blocul de registre se face pe **frontul descendent** al ceasului, deci o valoare scrisă în WB poate fi citită în ID în același ciclu, fără penalizare |
| **De date** (de exemplu load-use) | instrucțiuni `NoOP` puse în program după instrucțiunea care produce valoarea (planificare software) |
| **De control** (salturi) | registrele IF/ID și ID/EX sunt **golite (flush)** când un salt condiționat se ia sau când se decodifică un jump, plus delay slot-uri în program |

## Probleme rezolvate

- **Ciclu unic:** `bne` sărea greșit — am corectat sursa PC la `PCSrc = Branch·Zero·¬isBNE + Branch·¬Zero·isBNE`; `slt` dădea rezultate greșite pentru că registrele nu erau inițializate; adresa de salt folosea o extensie de semn greșită.
- **Pipeline:** conflict de citire/scriere în blocul de registre (rezolvat cu scriere pe frontul descendent); adresele de salt erau calculate greșit din cauza deplasării imediatului (corectat la `pc_4 + (ext_imm(29 downto 0) & "00")`).

## Rulare

Instrumente: **AMD Vivado 2024.2**, placa Digilent **Nexys A7**.

1. Se creează un proiect Vivado, se adaugă fișierele `.vhd` din [`single-cycle/src`](single-cycle/src) sau [`pipeline/src`](pipeline/src) (entitatea top: `test_env`) și fișierul de constrângeri [`constraints/NexysA7_test_env.xdc`](constraints/NexysA7_test_env.xdc).
2. Pentru pipeline, se rulează simularea comportamentală cu [`pipeline/sim/test_env_tb.vhd`](pipeline/sim/test_env_tb.vhd).
3. Se generează bitstream-ul, se programează placa, apoi se parcurge programul cu butonul și se urmăresc valorile cu switch-urile `SW[7:5]`.

## Structura

```
├── single-cycle/src/    # IFetch, ID, EX, MEM, UC, MPG, SSD, test_env (top)
├── pipeline/src/        # aceleași unități plus cele patru registre de pipeline în test_env
├── pipeline/sim/        # testbench
├── constraints/         # constrângerile de pini pentru Nexys A7
├── docs/                # documentația (PDF), schemele RTL, diagrama pipeline (XLSX)
└── media/               # figurile din acest README
```

## Autor

**Marius Furdui** — student la Calculatoare, Universitatea Tehnică din Cluj-Napoca
