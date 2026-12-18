# Pacman AI — Search algorithms & "Unstable Terrain" game mode

**🌐 Language:** **English** · [Română](README.ro.md)

Project for the **Artificial Intelligence** course, Technical University of Cluj-Napoca, Faculty of
Automation and Computer Science, 2026. Built on top of **[The Pacman Projects](http://ai.berkeley.edu)
(UC Berkeley CS188)**, in Python.

The work had two parts:

1. **Search algorithms** — depth-first, breadth-first, uniform-cost and A* graph search for the Pacman search problems (all autograder tests passed).
2. **Own extension — the *Unstable Terrain* game mode** — a new rule set in which floor tiles collapse into walls behind the agents, which required turning the walls into part of the per-successor game state.

> Full technical documentation (in Romanian): [`docs/Documentatie-Pacman.pdf`](docs/Documentatie-Pacman.pdf). The search algorithms are in [`search/search.py`](search/search.py).

<p align="center">
  <img src="media/unstable_before.png" alt="unstableMaze early in the game: three unstable tiles in the right column have already collapsed into walls" width="400">
  &nbsp;
  <img src="media/unstable_after.png" alt="unstableMaze near the end: collapsed tiles cut Pacman off from the remaining food" width="400">
</p>
<p align="center"><i>Left: a few moves in, three tiles in the right column have collapsed. Right: collapsed tiles cut Pacman off from all remaining food, so the game ends in a loss.</i></p>

---

## Part 1 — Search algorithms (results)

All four algorithms are graph searches built on the `SearchProblem` interface (start state, goal test, successors, path cost).

| Question | Algorithm | Autograder |
|---|---|:---:|
| q1 | Depth-first search (stack, LIFO) | 3/3 |
| q2 | Breadth-first search (queue, FIFO) | 3/3 |
| q3 | Uniform-cost search (priority queue on g(n)) | 3/3 |
| q4 | A* (priority queue on f(n) = g(n) + h(n)) | 3/3 |

The A* implementation **reopens states** when a cheaper path is found (it tracks the best known `g` for each state and skips stale queue entries). That keeps it optimal with heuristics that are admissible but not consistent, a case the autograder's `astar_expand` tests check and a naive "closed set" version fails.

**Comparison** (`SearchAgent` + `PositionSearchProblem`):

| Algorithm | mediumMaze cost | expanded | bigMaze cost | expanded |
|---|:---:|:---:|:---:|:---:|
| DFS | 130 | 146 | 210 | 390 |
| BFS | 68 | 269 | 210 | 620 |
| UCS | 68 | 269 | 210 | 620 |
| A* (Euclidean) | 68 | 226 | 210 | 557 |
| A* (Manhattan) | 68 | **221** | 210 | **549** |

DFS is fast but not optimal (130 vs. 68 on mediumMaze); BFS and UCS coincide because every move costs 1; A* finds the same optimal paths as BFS/UCS while expanding ~18 % fewer nodes, and the more informed Manhattan heuristic expands the fewest.

## Part 2 — *Unstable Terrain* game mode (own extension)

### Rules

- Tiles marked `~` in a `.lay` file behave like normal floor (with or without food) until an agent **leaves** them — then they **collapse into a permanent wall**.
- Collapsing happens on departure, never on arrival, and never under an agent that is still standing on the tile.
- If Pacman is **completely enclosed** (only `Stop` is legal), he loses.
- If, after a collapse or after eating, **no remaining food is reachable** from Pacman's position, the game ends in a loss — otherwise an isolated Pacman could wander forever.
- A trapped ghost stays in place (`Stop` fallback).

```
%%%%%%%%%%%%%%
%P...~....~G.%
%.%%.%%.%%.%.%
%~..~..~..~..%
%.%%.%%.%%.%.%
%....~....~..%
%%%%%%%%%%%%%%
```
<sub>`layouts/unstableMaze.lay` — 14×7, eight unstable tiles, one Pacman and one ghost.</sub>

### Key design problem: static layout vs. dynamic walls

The `Layout` object is read once and **shared by every branch of a search**. Marking collapsed tiles in `layout.walls` would leak one branch's collapses into all the others. Instead, the walls became part of the **game state** (`GameStateData.walls`), copied for every successor, and `__eq__` / `__hash__` include the wall grid so that two states with the same positions and food but different walls are not confused.

### What changed in the framework

| File | Change |
|---|---|
| `layout.py` | new `unstable` grid, parsed from `~`; `hasUnstable` flag so the extra checks run only on such maps |
| `game.py` | walls stored per state, copied on each successor; `_collapsedTile` marker; walls included in equality and hash |
| `pacman.py` | `collapseUnstableTile()`, called from `PacmanRules` and `GhostRules` when an agent leaves a tile; `Stop` fallback for trapped ghosts; loss when Pacman is enclosed; `foodReachable()` BFS after every collapse or food eaten |
| `graphicsDisplay.py` | redraws the walls whenever the state's wall grid changes, so collapsed tiles appear on screen |
| `layouts/unstableMaze.lay` | new test map |

The "unreachable food ⇒ loss" rule came from testing: an early version let some games on `unstableMaze` run forever. Checking only after collapses was not enough — Pacman could be isolated earlier and only later eat the last food in his zone — so the check also runs after eating. With the final version all 100 test games (seeds 0–99, `GreedyAgent` vs. `RandomGhost`) terminate.

## Running

Python 3, no extra packages (the graphics use Tkinter).

```bash
cd search
python pacman.py -l unstableMaze                                   # play the new mode with the keyboard
python pacman.py -l unstableMaze -p GreedyAgent -g RandomGhost     # watch a simple agent
python pacman.py -l unstableMaze -p GreedyAgent -q -n 100          # 100 games, no graphics
```

Search algorithms and autograder:

```bash
cd search
python pacman.py -l mediumMaze -p SearchAgent -a fn=dfs     # also bfs, ucs
python pacman.py -l mediumMaze -p SearchAgent -a fn=astar,heuristic=manhattanHeuristic
python autograder.py -q q4
```

## Limitations

- `SearchAgent` plans once on the initial walls; on unstable maps a path that crosses the same `~` tile twice becomes invalid — a proper agent would replan or model collapses inside the search problem.
- Simple reflex agents such as `GreedyAgent` lose every game on `unstableMaze`, since they do not anticipate collapses.

## Credits

The Pacman AI projects were developed at **UC Berkeley** — core projects and autograders by John DeNero and Dan Klein, student-side autograding by Brad Miller, Nick Hay and Pieter Abbeel — <http://ai.berkeley.edu>. The original licensing notice is kept in every source file.

**Marius Furdui** — Computer Science student, Technical University of Cluj-Napoca
