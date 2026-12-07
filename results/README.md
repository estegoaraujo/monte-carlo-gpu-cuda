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

## Speedup maximo (N hasta 1e9)

Carpeta: `large_N_1e9/`. Caso quarter_circle (dim 1), precision `double`,
reduccion kernel, una repeticion por punto, N de 1e3 a 1e9.

Tiempo total (ms) y speedup = tiempo_CPU / tiempo_GPU:

| N    | CPU (ms) | GPU (ms) | Speedup (CPU/GPU)        |
|------|----------|----------|--------------------------|
| 1e3  | 0.013    | 6.93     | 0.002x (GPU ~540x mas lenta) |
| 1e4  | 0.093    | 0.996    | 0.094x                   |
| 1e5  | 1.08     | 1.12     | ~1.0x (cruce real aqui)  |
| 1e6  | 9.39     | 2.02     | 4.7x                     |
| 1e7  | 93.96    | 5.66     | 16.6x                    |
| 1e8  | 956.4    | 43.2     | 22.1x                    |
| 1e9  | 9443.9   | 367.8    | **25.7x**                |

### Analisis

- **Speedup maximo ~26x** a N=1e9: la CPU tarda 9.4 s y la GPU 0.37 s.
- **El speedup crece con N y se satura**: 4.7x -> 16.6x -> 22.1x -> 25.7x. Cada
  salto es menor que el anterior; la GPU se acerca a su techo de rendimiento
  (14 SMs en la GTX 1650). Mas alla de cierto N el speedup se estabiliza ~26x.
- **A N pequeno la GPU es mucho mas lenta** (540x peor a N=1e3): todo es overhead
  de lanzamiento de kernels, init de cuRAND y transferencias para muy poco calculo.
- **Cruce real en N ~ 1e5**: a 1e5 hay practicamente empate (CPU 1.08 vs GPU
  1.12 ms). El resumen automatico reporta 1e6 porque es el primer N del barrido
  donde la GPU es estrictamente mas rapida, pero el punto de equilibrio esta
  entre 1e5 y 1e6.

Esta curva resume la tesis del proyecto: por debajo del umbral la GPU estorba
(domina el overhead); por encima acelera hasta ~26x (domina el paralelismo).

## Precision: float vs double

Carpeta: `precision_float/` (resultados en float). Se compara contra los datos
en double de `large_N_1e9/`. Caso quarter_circle (dim 1), N de 1e3 a 1e8.

La variante float se compila con la imagen `mc-gpu-float`
(`docker build --build-arg MC_FLOAT=ON ...`), que define `Real = float`.

Error absoluto en GPU (float promediado sobre 3 repeticiones vs double):

| N    | error float (medio) | error double | Diferencia        |
|------|---------------------|--------------|-------------------|
| 1e3  | ~0.0157             | 0.01578      | practicamente igual |
| 1e4  | ~0.0074             | 0.01154      | mismo orden       |
| 1e5  | ~0.00118            | 0.00160      | mismo orden       |
| 1e6  | ~0.00094            | 0.000116     | mismo orden       |
| 1e7  | ~0.00028            | 0.000352     | practicamente igual |
| 1e8  | ~0.00010            | 0.0000752    | mismo orden       |

### Analisis

En este rango, **float y double dan errores del mismo orden de magnitud**; el
cambio de precision de las muestras NO degrada apreciablemente el resultado. Dos
razones:

1. **El error Monte Carlo esta dominado por el error estadistico** (~N^-1/2), que
   es mucho mayor que el error de redondeo de float hasta N muy grande. El "ruido"
   del muestreo tapa el efecto de la precision.
2. **El acumulador del estimador siempre usa `double`**, aunque `Real` sea float
   (ver codigo y README principal). Esto evita el error de redondeo catastrofico
   que tendria una suma ingenua de millones de floats.

**Conclusion:** con un acumulador en double, usar float para las muestras no
afecta de forma apreciable la precision en el rango probado (hasta 1e8), porque
domina el error estadistico. El efecto de redondeo de float se volveria visible
si el acumulador fuese float, a N >> 1e9, o con integrandos de magnitudes muy
dispares. (float si puede ser util por memoria/ancho de banda, no se estudio aqui
el impacto en tiempo.)
