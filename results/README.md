# Resultados del estudio (evidencia)

Esta carpeta guarda los resultados **definitivos** del estudio Monte Carlo
CPU vs GPU, como evidencia de que se ejecutó en GPU NVIDIA real. A diferencia de
`data/` (carpeta de trabajo, regenerable e ignorada por git), lo que está aquí
**sí** se versiona y se incluye en el repositorio.

## Entorno de ejecución

Los resultados de esta carpeta se generaron en:

- **GPU:** NVIDIA GeForce GTX 1650 (arquitectura Turing, `sm_75`, 4 GB VRAM)
- **Entorno:** Docker (imagen `nvidia/cuda:12.4.1-devel-ubuntu22.04`) sobre
  Windows + WSL2, con `nvidia-container-toolkit`.
- **Compilación:** CPU en C++23 (`<random>`), GPU con CUDA 12.4 / cuRAND.
- **Precisión:** `double`.

## Cómo se regeneran

Desde la raíz del repo, con la imagen `mc-gpu` ya construida:

```bash
# Resultado por defecto (quarter_circle, dim 1, N = 1e3..1e8)
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu

# Luego se copian los archivos buenos de data/ a results/<caso>/
```

Ver el README principal del proyecto para el detalle de las opciones
(`--integrand`, `--dim`, `--nmax`, `--reduction`, etc.).

## Contenido

Cada subcarpeta corresponde a un caso de estudio (integrando + dimensión) y
contiene:

- `results.csv` — mediciones crudas (tiempos, estimador, error) de CPU y GPU.
- `time_vs_N_*.png` — tiempo total vs N (log-log), con el umbral de speedup.
- `error_vs_N_*.png` — error absoluto vs N, contra la referencia teórica N^(-1/2).

## Hallazgos

| Caso | Dim | Umbral de speedup (GPU > CPU) |
|------|-----|-------------------------------|
| quarter_circle (pi) | 1 | N ≈ 1e6 |

(Se irán añadiendo más casos a medida que se ejecuten.)
