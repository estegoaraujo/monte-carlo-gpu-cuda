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

Umbral de speedup = primer N (del barrido log, 1e3..1e8) donde el tiempo total
de la GPU (computo + transferencias) es menor que el de la CPU.

| Caso            | Dim | Valor analitico | Umbral de speedup (GPU > CPU) | Carpeta               |
|-----------------|-----|-----------------|-------------------------------|-----------------------|
| quarter_circle  | 1   | pi              | N ≈ 1e6                       | `quarter_circle_d1/`  |
| exp_x           | 1   | e - 1           | N ≈ 1e6                       | `exp_x_d1/`           |
| sum_coords      | 6   | d/2 = 3.0       | N ≈ 1e5                       | `sum_coords_d6/`      |
| unit_ball       | 4   | V_4 / 2^4       | N ≈ 1e5                       | `unit_ball_d4/`       |

### Observacion

Los integrandos **1D** cruzan en N ≈ 1e6, mientras que los **multidimensionales**
(4D, 6D) cruzan antes, en N ≈ 1e5. El motivo: en dimension mayor, cada muestra
Monte Carlo requiere generar mas numeros aleatorios y mas trabajo de evaluacion,
por lo que el computo pesa mas frente al overhead fijo (transferencias y
lanzamiento de kernels). Como la GPU paraleliza ese computo, amortiza su coste a
tamaños de muestra menores. En otras palabras, **la ventaja de la GPU aparece
antes cuanto mas costoso es evaluar el integrando**.

Todos los casos de la tabla se ejecutaron con precision `double` y reduccion por
kernel (memoria compartida). Ver las subcarpetas para los CSV y las graficas.

## Comparacion de reduccion: cuBLAS vs kernel

Carpeta: `reduction_compare/` (subcarpetas `cublas/` y `kernel/`).

Se compara el tiempo de la reduccion (suma de las N evaluaciones del integrando)
con las dos estrategias, sobre el mismo caso (quarter_circle, dim 1), precision
`double`, N hasta 1e7:

- **kernel**: reduccion propia en CUDA (memoria compartida, dos fases), fusionada
  con la generacion/evaluacion.
- **cublas**: suma como producto escalar `cublasDdot(v, unos)`; requiere
  materializar en VRAM el arreglo de valores y un vector de unos (2*N doubles).

Tiempo de computo en GPU (`time_compute_ms`), promedio de 3 repeticiones:

| N    | kernel (ms) | cuBLAS (ms) | kernel mas rapido |
|------|-------------|-------------|-------------------|
| 1e3  | ~0.36       | ~19         | ~53x              |
| 1e4  | ~0.25       | ~13         | ~52x              |
| 1e5  | ~0.31       | ~14.6       | ~47x              |
| 1e6  | ~0.67       | ~16.6       | ~25x              |
| 1e7  | ~4.41       | ~14.0       | ~3.2x             |

### Analisis

La reduccion por **kernel es mas rapida en todo el rango probado**. Dos razones:

1. **cuBLAS tiene un coste fijo de ~12-13 ms** que no baja aunque N sea pequeño:
   inicializar el handle (`cublasCreate`), reservar y rellenar el vector de unos
   de tamaño N, y lanzar el `Ddot`. A N=1e3, casi todo ese tiempo es overhead.
2. **El kernel fusiona la reduccion con la generacion/evaluacion**: cada hilo
   acumula su suma parcial sin escribir un arreglo O(N) a memoria global ni crear
   vectores auxiliares. Por eso su tiempo escala con el trabajo real (0.3 -> 4.4 ms).

La brecha se estrecha al crecer N (de ~53x a ~3.2x) porque el coste fijo de
cuBLAS se diluye. Con N mucho mayores cuBLAS podria acercarse, pero la variante
cuBLAS necesita 2*N doubles en VRAM, lo que con 4 GB limita N a ~1e8.

**Conclusion:** para este patron Monte Carlo, donde la reduccion puede fusionarse
con la evaluacion, la reduccion propia en kernel supera a cuBLAS. cuBLAS conviene
cuando el vector ya esta en memoria y se hacen muchas operaciones BLAS sobre el;
materializarlo solo para una suma unica no compensa su overhead.

> Entorno: GTX 1650 (sm_75), CUDA 12.4, Docker sobre WSL2. Reduccion cuBLAS
> acotada a N<=1e7 para caber holgado en 4 GB de VRAM.
