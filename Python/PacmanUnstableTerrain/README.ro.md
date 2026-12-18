# Pacman AI — algoritmi de căutare și modul de joc „Teren Instabil”

**🌐 Limbă:** [English](README.md) · **Română**

Proiect la disciplina **Inteligență Artificială**, Universitatea Tehnică din Cluj-Napoca, Facultatea de
Automatică și Calculatoare, 2026. Construit peste **[The Pacman Projects](http://ai.berkeley.edu)
(UC Berkeley CS188)**, în Python.

Proiectul are două părți:

1. **Algoritmi de căutare** — căutare în graf în adâncime, în lățime, cu cost uniform și A* pentru problemele de căutare Pacman (toate testele autograderului trecute).
2. **Extindere proprie — modul de joc *Teren Instabil*** — un set nou de reguli în care tile-urile de podea colapsează în ziduri în urma agenților, ceea ce a cerut ca zidurile să devină parte a stării jocului, separată pentru fiecare succesor.

> Documentația tehnică completă: [`docs/Documentatie-Pacman.pdf`](docs/Documentatie-Pacman.pdf). Algoritmii de căutare sunt în [`search/search.py`](search/search.py).

<p align="center">
  <img src="media/unstable_before.png" alt="unstableMaze la începutul partidei: trei tile-uri instabile din coloana din dreapta au colapsat deja" width="400">
  &nbsp;
  <img src="media/unstable_after.png" alt="unstableMaze spre final: tile-urile colapsate îl izolează pe Pacman de mâncarea rămasă" width="400">
</p>
<p align="center"><i>Stânga: după câteva mutări, trei tile-uri din coloana din dreapta au colapsat. Dreapta: tile-urile colapsate îl izolează pe Pacman de toată mâncarea rămasă, deci partida se încheie cu înfrângere.</i></p>

---

## Partea 1 — Algoritmi de căutare (rezultate)

Toți cei patru algoritmi sunt căutări în graf construite peste interfața `SearchProblem` (stare inițială, test de scop, succesori, costul drumului).

| Întrebare | Algoritm | Autograder |
|---|---|:---:|
| q1 | Depth-first search (stivă, LIFO) | 3/3 |
| q2 | Breadth-first search (coadă, FIFO) | 3/3 |
| q3 | Uniform-cost search (coadă de priorități după g(n)) | 3/3 |
| q4 | A* (coadă de priorități după f(n) = g(n) + h(n)) | 3/3 |

Implementarea A* **redeschide stările** când găsește un drum mai ieftin (reține cel mai mic `g` cunoscut pentru fiecare stare și ignoră intrările depășite din coadă). Astfel rămâne optimă și cu euristici admisibile dar neconsistente, caz verificat de testele `astar_expand` din autograder, la care o variantă naivă cu mulțime „closed” pică.

**Comparație** (`SearchAgent` + `PositionSearchProblem`):

| Algoritm | mediumMaze cost | expandate | bigMaze cost | expandate |
|---|:---:|:---:|:---:|:---:|
| DFS | 130 | 146 | 210 | 390 |
| BFS | 68 | 269 | 210 | 620 |
| UCS | 68 | 269 | 210 | 620 |
| A* (euclidiană) | 68 | 226 | 210 | 557 |
| A* (Manhattan) | 68 | **221** | 210 | **549** |

DFS e rapid, dar nu optim (130 față de 68 pe mediumMaze); BFS și UCS coincid, pentru că fiecare mutare costă 1; A* găsește aceleași drumuri optime ca BFS/UCS, expandând cu ~18 % mai puține noduri, iar euristica Manhattan, mai informativă, expandează cele mai puține.

## Partea 2 — modul *Teren Instabil* (extindere proprie)

### Reguli

- Tile-urile marcate cu `~` în fișierul `.lay` se comportă ca podeaua obișnuită (cu sau fără mâncare) până când un agent le **părăsește** — atunci **colapsează într-un zid permanent**.
- Colapsul are loc la plecare, niciodată la intrare, și niciodată sub un agent care încă stă pe tile.
- Dacă Pacman este **complet încercuit** (singura acțiune legală este `Stop`), pierde.
- Dacă, după un colaps sau după ce mănâncă, **nicio mâncare rămasă nu mai e accesibilă** din poziția lui Pacman, partida se încheie cu înfrângere — altfel un Pacman izolat s-ar plimba la nesfârșit.
- O fantomă blocată rămâne pe loc (acțiunea de rezervă `Stop`).

```
%%%%%%%%%%%%%%
%P...~....~G.%
%.%%.%%.%%.%.%
%~..~..~..~..%
%.%%.%%.%%.%.%
%....~....~..%
%%%%%%%%%%%%%%
```
<sub>`layouts/unstableMaze.lay` — 14×7, opt tile-uri instabile, un Pacman și o fantomă.</sub>

### Problema de proiectare: hartă statică vs. ziduri dinamice

Obiectul `Layout` este citit o singură dată și este **comun tuturor ramurilor căutării**. Dacă tile-urile colapsate ar fi marcate în `layout.walls`, colapsurile dintr-o ramură ar apărea în toate celelalte. De aceea zidurile au devenit parte a **stării jocului** (`GameStateData.walls`), copiate la fiecare succesor, iar `__eq__` / `__hash__` includ grila de ziduri, ca două stări cu aceleași poziții și aceeași mâncare, dar cu ziduri diferite, să nu fie confundate.

### Ce s-a modificat în cadru

| Fișier | Modificare |
|---|---|
| `layout.py` | grila nouă `unstable`, citită din `~`; indicatorul `hasUnstable`, ca verificările suplimentare să ruleze doar pe astfel de hărți |
| `game.py` | ziduri per stare, copiate la fiecare succesor; marcajul `_collapsedTile`; zidurile incluse în egalitate și hash |
| `pacman.py` | `collapseUnstableTile()`, apelată din `PacmanRules` și `GhostRules` când un agent părăsește un tile; `Stop` de rezervă pentru fantomele blocate; înfrângere când Pacman e încercuit; BFS-ul `foodReachable()` după fiecare colaps sau mâncare consumată |
| `graphicsDisplay.py` | redesenează zidurile când se schimbă grila de ziduri a stării, ca tile-urile colapsate să apară pe ecran |
| `layouts/unstableMaze.lay` | harta nouă de test |

Regula „mâncare inaccesibilă ⇒ înfrângere” a apărut în urma testării: o primă versiune lăsa unele partide pe `unstableMaze` să ruleze la nesfârșit. Verificarea doar după colaps nu ajungea — Pacman putea fi izolat mai devreme și abia apoi să mănânce ultima mâncare din zona lui — așa că verificarea rulează și după consumarea mâncării. Cu versiunea finală, toate cele 100 de partide de test (semințe 0–99, `GreedyAgent` contra `RandomGhost`) se termină.

## Rulare

Python 3, fără pachete suplimentare (grafica folosește Tkinter).

```bash
cd search
python pacman.py -l unstableMaze                                   # joci modul nou de la tastatură
python pacman.py -l unstableMaze -p GreedyAgent -g RandomGhost     # urmărești un agent simplu
python pacman.py -l unstableMaze -p GreedyAgent -q -n 100          # 100 de partide, fără grafică
```

Algoritmii de căutare și autograderul:

```bash
cd search
python pacman.py -l mediumMaze -p SearchAgent -a fn=dfs     # și bfs, ucs
python pacman.py -l mediumMaze -p SearchAgent -a fn=astar,heuristic=manhattanHeuristic
python autograder.py -q q4
```

## Limitări

- `SearchAgent` își face planul o singură dată, pe zidurile inițiale; pe hărțile instabile, un drum care trece de două ori prin același tile `~` devine invalid — un agent corect ar trebui să replanifice sau să modeleze colapsul în problema de căutare.
- Agenții reactivi simpli, ca `GreedyAgent`, pierd toate partidele pe `unstableMaze`, pentru că nu anticipează colapsul.

## Credite

Proiectele Pacman AI au fost dezvoltate la **UC Berkeley** — proiectele de bază și autograderele de John DeNero și Dan Klein, autogradarea pe partea de student de Brad Miller, Nick Hay și Pieter Abbeel — <http://ai.berkeley.edu>. Nota de licență originală este păstrată în fiecare fișier sursă.

**Marius Furdui** — student la Calculatoare, Universitatea Tehnică din Cluj-Napoca
