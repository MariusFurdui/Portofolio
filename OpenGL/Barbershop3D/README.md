# Barbershop 3D — interactive OpenGL scene

**🌐 Language:** **English** · [Română](README.ro.md)

> Full technical documentation (in Romanian): [`docs/Documentatie-Barbershop3D.pdf`](docs/Documentatie-Barbershop3D.pdf).

An interactive 3D interior of a barbershop, written in **C++ and OpenGL 4.1** (GLFW, GLEW, GLM,
tinyobjloader, stb_image). The scene combines three light types with Blinn-Phong shading,
**shadow mapping**, fog, a particle effect, animated objects, collision detection and a free-flying
camera with an automatic presentation tour.

*Project for the **Computer Graphics** course (Prelucrare Grafică), Technical University of Cluj-Napoca, Faculty of Automation and Computer Science, 2026.*

<p align="center"><img src="media/scena.png" alt="Barbershop scene: two barber chairs, mirrors, a rotating barber pole and a checkered floor" width="760"></p>

## Features

- **First-person camera** — WASD + mouse look (yaw/pitch, pitch clamped to ±89°), with **AABB collision detection** against the walls and furniture.
- **Presentation mode** — the camera flies on an ellipse around the room, always looking at its centre.
- **Three light sources**, toggled independently: directional (global), point light with distance attenuation, and a **spotlight** with a soft edge between an inner (20°) and outer (30°) cone.
- **Blinn-Phong lighting** computed per fragment in eye space, with diffuse and specular texture maps from the `.mtl` files.
- **Shadow mapping** — 2048×2048 depth map rendered from the light's point of view, with a slope-dependent bias against shadow acne.
- **Exponential-squared fog**.
- **Flat / smooth shading** switch — flat normals computed in the fragment shader from `dFdx` / `dFdy`.
- **Render modes** — solid, wireframe and points (`glPolygonMode`).
- **Particles** — a "haircut" effect: 60 hair strands fall with gravity around the chair and settle on the floor.
- **Animations** — the barber pole spins continuously; the chair rotates and moves up/down.

## Gallery

| Presentation tour | Spotlight only |
|:---:|:---:|
| <img src="media/04-presentation.jpg" width="380"> | <img src="media/06-spot-light.jpg" width="380"> |
| **Shadows** | **Fog** |
| <img src="media/07-shadows.jpg" width="380"> | <img src="media/08-fog.jpg" width="380"> |
| **Smooth shading** | **Flat shading** |
| <img src="media/09-smooth-shading.jpg" width="380"> | <img src="media/10-flat-shading.jpg" width="380"> |
| **Hair particles** | **Wireframe** |
| <img src="media/11-hair-particles.jpg" width="380"> | <img src="media/12-wireframe.jpg" width="380"> |

## Controls

| Key | Action |
|---|---|
| `W` `A` `S` `D` / mouse | move / look around |
| `C` | start / stop the presentation tour |
| `Q` / `E` | rotate the chair |
| `Z` / `X` | raise / lower the chair |
| `1` / `2` / `3` | solid / wireframe / points |
| `4` | flat / smooth shading |
| `K` / `L` / `J` | toggle directional / point / spot light |
| `H` | "haircut": hair particles fall around the chair |
| `F` | toggle fog |
| `Esc` | exit |

## Implementation notes

- **Spotlight cone:** `intensity = clamp((θ − cos30°) / (cos20° − cos30°), 0, 1)`, where `θ = dot(L, −spotDir)`; cosines are compared instead of angles.
- **Point light attenuation:** `1 / (1 + 0.09·d + 0.032·d²)`.
- **Fog:** `fogFactor = exp(−(d · 0.08)²)`, then `mix(fogColor, color, fogFactor)`.
- **Shadows:** the room shell (floor, walls, ceiling) is left out of the depth pass, so the ceiling does not shadow the whole scene.
- **Collisions:** the camera position is tested against the room bounds and 5 axis-aligned boxes (two workstations, two chairs, the pole) enlarged by 0.3 m; a colliding move is undone.
- **Instancing by transform:** the same model (table, mirror, chair, hair strand) is drawn several times with different model matrices.

## Building

The project is a Visual Studio 2022 (v143) solution for Windows.

1. Get **GLFW**, **GLEW** (static) and **GLM**.
2. Open [`src/ProiectPGbarbershop.vcxproj`](src/ProiectPGbarbershop.vcxproj) and point *Additional Include / Library Directories* to those libraries (the project links `glfw3.lib`, `glew32s.lib`, `opengl32.lib`).
3. Build and run with `src/` as the working directory, so that `models/` and `shaders/` are found.

## Repository structure

```
├── src/
│   ├── main.cpp                 # scene, input, lights, shadows, particles, collisions
│   ├── Camera / Shader / Window / Mesh / Model3D (.cpp/.hpp)
│   ├── shaders/                 # basic.vert/.frag, depthMap.vert/.frag
│   └── models/                  # .obj/.mtl models and textures
├── docs/Documentatie-Barbershop3D.pdf
└── media/                       # screenshots
```

## Author

**Marius Furdui** — Computer Science student, Technical University of Cluj-Napoca
