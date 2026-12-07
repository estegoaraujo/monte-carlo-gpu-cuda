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
├── data/                        # resultados generados (CSV + PNG)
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

### Opciones del script

```bash
docker run --rm --gpus all mc-gpu bash docker/build_and_run.sh \
    --integrand unit_ball --dim 4 \
    --nmin 1000 --nmax 1000000000 --npoints 7 \
    --repeats 3 --reduction cublas --rng philox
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
cmake -S . -B build_float -DMC_USE_FLOAT=ON && cmake --build build_float -j
```

El acumulador del estimador en CPU siempre usa `double` para medir el error de
forma limpia, aunque la evaluación del integrando use `Real = float`.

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

> **Nota de entorno:** este repo se desarrolló en un sandbox sin GPU. La parte de
> CPU (incluidos los sanitizers y el barrido) se compiló y ejecutó allí; la parte
> de GPU está escrita para `nvcc` + GPU y se compila/ejecuta en el contenedor o en
> una máquina con CUDA.
