# Proyecto 30 — Integración Monte Carlo en GPU (CUDA/cuRAND) vs CPU (C++23)

**Curso:** Programación e Introducción a Métodos Numéricos — Grupo 2
**Integrantes:** María Paula Tuquerres · Joffer Becerra · Sergio Araújo · Isabella Camargo

## Objetivo

Determinar **a partir de qué tamaño de muestra $N$** la integración Monte Carlo
en GPU (CUDA + cuRAND), **incluyendo las transferencias host↔device**, supera en
tiempo a la versión secuencial equivalente en CPU implementada con `<random>`
de C++23.

El estimador Monte Carlo de una integral sobre el hipercubo unidad $[0,1]^d$ es

$$ I \approx \frac{1}{N}\sum_{i=1}^{N} f(x_i), \qquad x_i \sim \mathcal{U}([0,1]^d), $$

cuyo error decae teóricamente como $\sim N^{-1/2}$, independientemente de la
dimensión. Validamos contra el valor analítico conocido y estudiamos tanto el
**desempeño** (tiempo vs $N$) como la **precisión** (error vs $N$).

La propuesta original del proyecto está en
[`Propuesta_Proyecto_30_Monte_Carlo_GPU.pdf`](Propuesta_Proyecto_30_Monte_Carlo_GPU.pdf).

## Resultados (validados en GPU real)

Todo el estudio se ejecutó en una **NVIDIA GeForce GTX 1650** (Turing, `sm_75`,
4 GB VRAM) vía Docker sobre Windows + WSL2. Los CSV y las gráficas están en
[`results/`](results/), con el análisis completo en
[`results/README.md`](results/README.md).

**Umbral de speedup** (primer $N$ donde la GPU supera a la CPU):

| Integrando        | Dim | Umbral (GPU > CPU) |
|-------------------|-----|--------------------|
| `quarter_circle`  | 1   | $N \approx 10^6$   |
| `exp_x`           | 1   | $N \approx 10^6$   |
| `sum_coords`      | 6   | $N \approx 10^5$   |
| `unit_ball`       | 4   | $N \approx 10^5$   |

Hallazgos principales:

- **La GPU gana antes cuanto más cuesta evaluar el integrando.** Los casos 1D
  cruzan en $N\approx10^6$; los multidimensionales (4D, 6D) cruzan un orden de
  magnitud antes ($N\approx10^5$), porque cada muestra exige más generación y
  cómputo, que es justo lo que la GPU paraleliza.
- **Speedup máximo ~26×** a $N=10^9$ (CPU 9.4 s → GPU 0.37 s). El speedup crece
  con $N$ y se satura cerca del techo de los 14 SMs de la GTX 1650.
- **Reducción kernel vs cuBLAS:** la reducción propia en kernel es 3–53× más
  rápida que cuBLAS en este patrón, porque cuBLAS arrastra un coste fijo
  (~12-13 ms) de handle + vector de unos, mientras el kernel fusiona la
  reducción con la evaluación sin materializar un arreglo $O(N)$.
- **float vs double:** en el rango probado (hasta $10^8$) ambos dan error del
  mismo orden, porque domina el error estadístico ($\sim N^{-1/2}$) y el
  acumulador siempre usa `double`. El redondeo de float solo se notaría con
  acumulador en float, $N\gg10^9$, o integrandos mal escalados.
- **Convergencia $\sim N^{-1/2}$ confirmada** en los cuatro integrandos.

## Integrandos implementados

| Nombre          | Definición                              | Dominio       | Valor analítico     |
|-----------------|-----------------------------------------|---------------|---------------------|
| `quarter_circle`| $4\sqrt{1-x^2}$                         | $[0,1]$       | $\pi$               |
| `exp_x`         | $e^{x}$                                 | $[0,1]$       | $e-1$               |
| `sum_coords`    | $\sum_{i=1}^{d} x_i$                     | $[0,1]^d$     | $d/2$               |
| `unit_ball`     | $\mathbb{1}[\lVert x\rVert \le 1]$      | $[0,1]^d$     | $V_d / 2^d$         |

donde $V_d = \pi^{d/2}/\Gamma(d/2+1)$ es el volumen de la bola unidad.

## Estructura del repositorio

```
monte-carlo-gpu-cuda/
├── .github/workflows/ci.yml      # CI: compila CPU, corre sanitizers, valida convergencia
├── docker/
│   ├── Dockerfile                # imagen nvidia/cuda, compila todo con CMake
│   └── build_and_run.sh          # compila + barrido + gráficas (entrypoint)
├── src/
│   ├── cpu/mc_cpu.cpp            # versión CPU, <random>, C++23
│   ├── gpu/mc_curand.cu         # versión GPU, CUDA + cuRAND, eventos CUDA
│   ├── gpu/mc_cublas_red.cu     # reducción alternativa con cuBLAS (dot)
│   └── common/
│       ├── integrands.hpp       # integrandos (host+device) y valores analíticos
│       └── timer_csv.hpp        # cronómetro de host y escritura de CSV
├── analysis/
│   ├── benchmark_sweep.py       # barrido de N en escala log, CPU y GPU
│   └── plot_results.py          # gráficas tiempo vs N y error vs N
├── results/                     # resultados definitivos (evidencia, versionados)
│   ├── README.md                # análisis completo de las 4 pruebas
│   ├── quarter_circle_d1/  exp_x_d1/  sum_coords_d6/  unit_ball_d4/
│   ├── reduction_compare/       # cuBLAS vs kernel
│   ├── large_N_1e9/             # speedup máximo hasta N=1e9
│   └── precision_float/         # estudio float vs double
├── data/                        # resultados de trabajo (regenerables, ignorados)
├── Propuesta_Proyecto_30_Monte_Carlo_GPU.pdf   # propuesta del proyecto
├── CMakeLists.txt
└── README.md
```

## Requisitos

- **Para ejecutar en GPU:** GPU NVIDIA, driver, `nvidia-container-toolkit`, y al
  menos ~2 GB de VRAM y 4 GB de RAM. La imagen base es `nvidia/cuda:12.4.1-devel`.
- **Para compilar sin GPU:** solo CMake ≥ 3.18 y un `g++` con C++23 (g++-13
  recomendado). La parte de GPU se omite automáticamente.

## Uso con Docker (forma recomendada para la evaluación)

```bash
# 1. Construir la imagen (compila CPU y GPU; la compilación CUDA no necesita GPU)
docker build -t mc-gpu -f docker/Dockerfile .

# 2a. Ejecutar CON GPU (requiere nvidia-container-toolkit en el host):
docker run --rm --gpus all mc-gpu

# 2b. Ejecutar SIN GPU (solo la parte CPU, como respaldo):
docker run --rm mc-gpu bash docker/build_and_run.sh --cpu-only
```

El contenedor ejecuta `docker/build_and_run.sh`, que corre el barrido de $N$ y
deja en `data/` el CSV y las gráficas. Para extraer los resultados al host:

```bash
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu
```

> **Compatibilidad de GPU:** por defecto la imagen se compila para varias
> arquitecturas (Turing, Ampere y Ada: `75;80;86;89`), así funciona en casi
> cualquier GPU NVIDIA moderna sin configuración extra. Si tu GPU es muy nueva
> (Hopper = 90) o muy antigua (Volta = 70), o quieres un build más rápido para una
> sola arquitectura, pásala al construir:
> `docker build --build-arg CUDA_ARCH=86 -t mc-gpu -f docker/Dockerfile .`

### Opciones del script

```bash
docker run --rm --gpus all mc-gpu bash docker/build_and_run.sh \
    --integrand unit_ball --dim 4 \
    --nmin 1000 --nmax 1000000000 --npoints 7 \
    --repeats 3 --reduction cublas --rng philox
```

## Guía de ejecución: cómo compilar y cómo generar cada prueba

Esta sección es el paso a paso para reproducir todo el estudio. Asume que estás
en la raíz del repositorio y que tienes Docker con soporte de GPU NVIDIA
(`nvidia-container-toolkit`). Todos los resultados ya generados están en
[`results/`](results/) como referencia.

### Paso 0 — Compilar (construir la imagen Docker)

Un solo comando compila la versión de CPU y la de GPU dentro del contenedor:

```bash
docker build -t mc-gpu -f docker/Dockerfile .
```

- La compilación de CUDA **no requiere GPU presente**, solo el toolkit (incluido
  en la imagen base `nvidia/cuda:12.4.1-devel`).
- Por defecto compila para varias arquitecturas (`75;80;86;89`); ver la nota de
  "Compatibilidad de GPU" más arriba si tu GPU es distinta.
- Para verificar que la imagen es autosuficiente (como en una máquina nueva),
  se puede construir sin caché: `docker build --no-cache -t mc-gpu -f docker/Dockerfile .`

> Todas las ejecuciones usan `-v "$PWD/data:/work/data"` para que el CSV y las
> gráficas queden en la carpeta `data/` del host. En Linux, tras cada corrida los
> archivos pueden quedar como `root`; recupéralos con
> `sudo chown -R $USER:$USER data/`.

### Paso 1 — Ejecución por defecto (umbral de speedup, caso base)

```bash
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu
```

Corre el barrido `quarter_circle` (1D), N de 1e3 a 1e8, 3 repeticiones, CPU vs
GPU. Al final imprime el umbral de speedup y deja en `data/`:
`results.csv`, `time_vs_N_quarter_circle_d1.png`, `error_vs_N_quarter_circle_d1.png`.

### Prueba (a) — Los cuatro integrandos

```bash
# a.1  Cuarto de circulo (pi), 1D  -- es tambien el caso por defecto del Paso 1
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand quarter_circle --dim 1

# a.2  e^x, 1D
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand exp_x --dim 1

# a.3  Suma de coordenadas, 6D
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand sum_coords --dim 6

# a.4  Bola unidad, 4D
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand unit_ball --dim 4
```

### Prueba (b) — Reducción cuBLAS vs kernel

Mismo caso con las dos estrategias de reducción (N acotado a 1e7 para caber en
4 GB de VRAM con la variante cuBLAS):

```bash
# b.1  Reduccion con cuBLAS
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand quarter_circle --dim 1 \
  --reduction cublas --nmax 10000000 --npoints 5

# b.2  Reduccion con kernel (mismo rango, para comparar)
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand quarter_circle --dim 1 \
  --reduction kernel --nmax 10000000 --npoints 5
```

### Prueba (c) — N grande (speedup máximo, hasta 1e9)

```bash
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu \
  bash docker/build_and_run.sh --integrand quarter_circle --dim 1 \
  --reduction kernel --nmin 1000 --nmax 1000000000 --npoints 7 --repeats 1
```

> A N=1e9 la CPU es secuencial y tarda varios segundos por corrida; por eso aquí
> usamos `--repeats 1`. Usar `--reduction kernel` (no cuBLAS), que es el único
> viable a ese tamaño con 4 GB de VRAM.

### Prueba (d) — Precisión float vs double

La precisión se fija al compilar, así que se construye una imagen aparte en float:

```bash
# d.1  Construir imagen en modo float
docker build --build-arg MC_FLOAT=ON -t mc-gpu-float -f docker/Dockerfile .

# d.2  Ejecutar el barrido con la imagen float
docker run --rm --gpus all -v "$PWD/data:/work/data" mc-gpu-float \
  bash docker/build_and_run.sh --integrand quarter_circle --dim 1 \
  --reduction kernel --nmax 100000000 --npoints 6 --repeats 3
```

Comparar el `abs_error` del CSV resultante contra el de un barrido en `double`
(imagen `mc-gpu`) con el mismo rango.

### Parámetros disponibles de `build_and_run.sh`

| Parámetro      | Qué hace                                   | Valores / ejemplo              |
|----------------|--------------------------------------------|--------------------------------|
| `--integrand`  | Función a integrar                         | `quarter_circle`, `exp_x`, `sum_coords`, `unit_ball` |
| `--dim`        | Dimensión (para los multidimensionales)    | `--dim 4`                      |
| `--nmin`/`--nmax` | Rango de N (escala logarítmica)         | `--nmin 1000 --nmax 1000000000`|
| `--npoints`    | Número de valores de N en el barrido       | `--npoints 7`                  |
| `--repeats`    | Repeticiones por punto (se promedian)      | `--repeats 3`                  |
| `--reduction`  | Estrategia de suma                         | `kernel`, `cublas`             |
| `--rng`        | Generador de números aleatorios en GPU     | `philox`, `xorwow`             |
| `--cpu-only`   | Ejecutar solo la CPU (sin GPU)             | (sin valor)                    |

### Verificación de correctitud (sanitizers)

La versión de CPU se comprueba con AddressSanitizer + UndefinedBehaviorSanitizer
dentro del contenedor:

```bash
docker run --rm mc-gpu bash -lc \
  'ASAN_OPTIONS=detect_leaks=1 ./build/mc_cpu_asan --integrand unit_ball --dim 5 --N 200000'
```

## Uso local sin Docker

```bash
# CPU (y GPU si hay CUDA):
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j

# Una corrida puntual:
./build/mc_cpu    --integrand quarter_circle --N 1000000 --csv data/results.csv --append
./build/mc_curand --integrand quarter_circle --N 1000000 --rng philox \
                  --reduction kernel --csv data/results.csv --append   # requiere GPU

# Barrido + gráficas:
python3 analysis/benchmark_sweep.py --nmax 100000000 --npoints 6 --repeats 3
python3 analysis/plot_results.py --integrand quarter_circle --dim 1
```

## Metodología de medición (clave para el umbral de speedup)

Para que el cálculo del *speedup* sea riguroso, los tiempos de GPU se miden con
**eventos CUDA** (`cudaEvent_t`) separando tres componentes, que se guardan en
columnas distintas del CSV:

- `time_h2d_ms` — inicialización / transferencias host→device (setup de estados cuRAND).
- `time_compute_ms` — generación de números + evaluación del integrando + reducción.
- `time_d2h_ms` — transferencia device→host del resultado.
- `time_total_ms` — **suma de los tres**, y es lo que se compara contra el tiempo
  total de la CPU para definir el umbral de $N$.

En la CPU, `time_total_ms` cubre generación + evaluación + acumulación (todo es
"cómputo"; no hay transferencias). El umbral reportado por `plot_results.py` es
el primer $N$ del barrido donde `time_total` de GPU < `time_total` de CPU.

### Reducción: tres baselines

1. **`kernel`** — reducción propia en CUDA (memoria compartida, dos fases).
2. **`cublas`** — suma vía producto escalar `cublasDdot`/`cublasSdot` contra un
   vector de unos (`sum(v) = v · 1`).
3. *(Opcional)* `thrust::reduce` como tercer punto de comparación.

## Nota sobre precisión (float vs double)

Por defecto se usa **`double`**. Sumar millones de muestras en `float` acumula
error de redondeo y distorsiona tanto la precisión como la comparación de la
reducción. Para estudiar ese efecto se puede compilar en `float`:

```bash
# Local:
cmake -S . -B build_float -DMC_USE_FLOAT=ON && cmake --build build_float -j

# Con Docker (imagen separada en float):
docker build --build-arg MC_FLOAT=ON -t mc-gpu-float -f docker/Dockerfile .
```

El acumulador del estimador siempre usa `double` (en CPU y GPU) para medir el
error de forma limpia, aunque la evaluación del integrando use `Real = float`.
Ver el estudio empírico en [`results/README.md`](results/README.md).

## Correctitud (sanitizers)

La versión de CPU se verifica con AddressSanitizer + UndefinedBehaviorSanitizer,
según pide el proyecto:

```bash
cmake --build build --target mc_cpu_asan
ASAN_OPTIONS=detect_leaks=1 ./build/mc_cpu_asan --integrand unit_ball --dim 5 --N 200000
```

El CI (`.github/workflows/ci.yml`) ejecuta esto en cada push, además de verificar
que el error converge hacia el valor analítico y que el Dockerfile construye.

## Salida (CSV)

Columnas de `data/results.csv`:

```
device, integrand, dim, N, precision, estimate, analytic, abs_error, rel_error,
time_compute_ms, time_h2d_ms, time_d2h_ms, time_total_ms, reduction, seed
```

Las filas de CPU dejan en `0` las columnas de transferencia, de modo que ambas
implementaciones comparten el mismo formato.

> **Nota de entorno:** el esqueleto se desarrolló en un sandbox sin GPU (donde se
> compiló y ejecutó la parte de CPU con sanitizers y el barrido). La parte de GPU
> (CUDA/cuRAND/cuBLAS) se compiló y **ejecutó en una GPU NVIDIA real** (GeForce
> GTX 1650, `sm_75`) vía Docker sobre WSL2; todos los resultados de `results/`
> provienen de esa ejecución.
