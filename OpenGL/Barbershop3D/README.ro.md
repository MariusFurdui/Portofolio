# Barbershop 3D — scenă interactivă în OpenGL

**🌐 Limbă:** [English](README.md) · **Română**

> Documentația tehnică completă: [`docs/Documentatie-Barbershop3D.pdf`](docs/Documentatie-Barbershop3D.pdf).

Interiorul unei frizerii, redat 3D și interactiv, scris în **C++ și OpenGL 4.1** (GLFW, GLEW, GLM,
tinyobjloader, stb_image). Scena combină trei tipuri de lumină cu iluminare Blinn-Phong,
**umbre prin shadow mapping**, ceață, un efect de particule, obiecte animate, coliziuni și o cameră
liberă cu animație automată de prezentare.

*Proiect la disciplina **Prelucrare Grafică**, Universitatea Tehnică din Cluj-Napoca, Facultatea de Automatică și Calculatoare, 2026.*

<p align="center"><img src="media/scena.png" alt="Scena frizeriei: două scaune de frizerie, oglinzi, un barber pole care se rotește și podea în carouri" width="760"></p>

## Funcționalități

- **Cameră la persoana întâi** — W/A/S/D + mouse (yaw/pitch, pitch limitat la ±89°), cu **coliziuni AABB** cu pereții și mobilierul.
- **Animație de prezentare** — camera se mișcă pe o elipsă în jurul camerei, privind mereu spre centrul ei.
- **Trei surse de lumină**, care se pot opri separat: direcțională (globală), punctiformă cu atenuare și **spot** cu margine fină între un con interior (20°) și unul exterior (30°).
- **Iluminare Blinn-Phong** calculată per fragment în coordonate de vedere, cu texturi difuze și speculare citite din fișierele `.mtl`.
- **Shadow mapping** — hartă de adâncime de 2048×2048 desenată din punctul de vedere al luminii, cu bias dependent de unghi împotriva „shadow acne”.
- **Ceață exponențial pătratică**.
- **Flat / smooth shading** — normalele „flat” se calculează în fragment shader din `dFdx` / `dFdy`.
- **Moduri de vizualizare** — solid, wireframe și puncte (`glPolygonMode`).
- **Particule** — efectul „tunsoare”: 60 de fire de păr cad cu gravitație în jurul scaunului și rămân pe podea.
- **Animații** — barber pole-ul se rotește continuu; scaunul se rotește și se ridică / coboară.

## Galerie

| Animația de prezentare | Doar spotul aprins |
|:---:|:---:|
| <img src="media/04-presentation.jpg" width="380"> | <img src="media/06-spot-light.jpg" width="380"> |
| **Umbre** | **Ceață** |
| <img src="media/07-shadows.jpg" width="380"> | <img src="media/08-fog.jpg" width="380"> |
| **Smooth shading** | **Flat shading** |
| <img src="media/09-smooth-shading.jpg" width="380"> | <img src="media/10-flat-shading.jpg" width="380"> |
| **Fire de păr (particule)** | **Wireframe** |
| <img src="media/11-hair-particles.jpg" width="380"> | <img src="media/12-wireframe.jpg" width="380"> |

## Comenzi

| Tasta | Acțiune |
|---|---|
| `W` `A` `S` `D` / mouse | mișcarea / rotirea camerei |
| `C` | pornește / oprește animația de prezentare |
| `Q` / `E` | rotește scaunul |
| `Z` / `X` | ridică / coboară scaunul |
| `1` / `2` / `3` | solid / wireframe / puncte |
| `4` | flat / smooth shading |
| `K` / `L` / `J` | lumina direcțională / punctiformă / spot on-off |
| `H` | „tunsoare”: cad fire de păr în jurul scaunului |
| `F` | ceață on-off |
| `Esc` | ieșire |

## Detalii de implementare

- **Conul spotului:** `intensitate = clamp((θ − cos30°) / (cos20° − cos30°), 0, 1)`, unde `θ = dot(L, −direcțiaSpotului)`; se compară cosinusuri, nu unghiuri.
- **Atenuarea luminii punctiforme:** `1 / (1 + 0.09·d + 0.032·d²)`.
- **Ceața:** `fogFactor = exp(−(d · 0.08)²)`, apoi `mix(fogColor, color, fogFactor)`.
- **Umbre:** camera propriu-zisă (podea, pereți, tavan) nu este desenată în harta de adâncime, altfel tavanul ar umbri toată scena.
- **Coliziuni:** poziția camerei este testată față de limitele camerei și de 5 cutii aliniate cu axele (două posturi, două scaune, barber pole-ul), mărite cu 0,3 m; o mișcare cu coliziune este anulată.
- **Refolosirea modelelor:** același model (masă, oglindă, scaun, fir de păr) este desenat de mai multe ori, cu matrice model diferite.

## Compilare

Proiectul este pentru Visual Studio 2022 (v143), pe Windows.

1. Instalează **GLFW**, **GLEW** (static) și **GLM**.
2. Deschide [`src/ProiectPGbarbershop.vcxproj`](src/ProiectPGbarbershop.vcxproj) și setează *Additional Include / Library Directories* către aceste biblioteci (se leagă `glfw3.lib`, `glew32s.lib`, `opengl32.lib`).
3. Compilează și rulează cu `src/` ca director de lucru, ca să fie găsite `models/` și `shaders/`.

## Structura

```
├── src/
│   ├── main.cpp                 # scena, input, lumini, umbre, particule, coliziuni
│   ├── Camera / Shader / Window / Mesh / Model3D (.cpp/.hpp)
│   ├── shaders/                 # basic.vert/.frag, depthMap.vert/.frag
│   └── models/                  # modele .obj/.mtl și texturi
├── docs/Documentatie-Barbershop3D.pdf
└── media/                       # capturi de ecran
```

## Autor

**Marius Furdui** — student la Calculatoare, Universitatea Tehnică din Cluj-Napoca
