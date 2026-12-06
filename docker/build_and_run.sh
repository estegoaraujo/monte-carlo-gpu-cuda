#!/usr/bin/env bash
# =============================================================================
# build_and_run.sh  -  Compila y ejecuta el estudio Monte Carlo CPU vs GPU.
#
# Pensado para correr dentro del contenedor Docker (ver docker/Dockerfile),
# pero tambien sirve en una maquina local con CUDA + CMake instalados.
#
# Pasos:
#   1. Configura y compila con CMake (si aun no esta compilado).
#   2. Ejecuta el barrido de N (benchmark_sweep.py) para CPU y, si hay binario
#      de GPU, tambien GPU.
#   3. Genera las graficas de tiempo y error (plot_results.py).
#
# Opciones:
#   --cpu-only     no usar el binario de GPU aunque exista (util sin GPU).
#   --integrand X  integrando a estudiar (def quarter_circle).
#   --dim D        dimension (def 1).
#   --nmin / --nmax / --npoints   rango de N (def 1000 .. 1e8, 6 puntos).
#   --repeats R    repeticiones por punto (def 3).
#   --reduction    kernel|cublas (def kernel).
#   --rng          philox|xorwow (def philox).
#
# Ejemplos:
#   docker run --rm --gpus all mc-gpu
#   docker run --rm mc-gpu bash docker/build_and_run.sh --cpu-only
#   bash docker/build_and_run.sh --integrand unit_ball --dim 4 --nmax 100000000
# =============================================================================
set -euo pipefail

# Ubicarse en la raiz del proyecto (un nivel arriba de docker/).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

# ---- Valores por defecto ----
CPU_ONLY=0
INTEGRAND="quarter_circle"
DIM=1
NMIN=1000
NMAX=100000000
NPOINTS=6
REPEATS=3
SEED=42
REDUCTION="kernel"
RNG="philox"
CSV="data/results.csv"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --cpu-only)   CPU_ONLY=1; shift;;
        --integrand)  INTEGRAND="$2"; shift 2;;
        --dim)        DIM="$2"; shift 2;;
        --nmin)       NMIN="$2"; shift 2;;
        --nmax)       NMAX="$2"; shift 2;;
        --npoints)    NPOINTS="$2"; shift 2;;
        --repeats)    REPEATS="$2"; shift 2;;
        --seed)       SEED="$2"; shift 2;;
        --reduction)  REDUCTION="$2"; shift 2;;
        --rng)        RNG="$2"; shift 2;;
        --csv)        CSV="$2"; shift 2;;
        -h|--help)
            sed -n '2,40p' "$0"; exit 0;;
        *) echo "Opcion no reconocida: $1"; exit 2;;
    esac
done

echo "=============================================="
echo " Proyecto 30 - Monte Carlo GPU (CUDA) vs CPU"
echo "=============================================="

# ---- 1. Compilacion ----
if [[ ! -x build/mc_cpu ]]; then
    echo "[build] Configurando y compilando con CMake..."
    GEN=""
    if command -v ninja >/dev/null 2>&1; then GEN="-G Ninja"; fi
    # shellcheck disable=SC2086
    cmake -S . -B build ${GEN} -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j
else
    echo "[build] Binarios ya compilados en build/ (omitiendo compilacion)."
fi

mkdir -p data

# ---- 1b. Chequeo de GPU ----
GPU_BIN="build/mc_curand"
USE_GPU=1
if [[ "${CPU_ONLY}" -eq 1 ]]; then
    echo "[run] Modo --cpu-only: se ignora la GPU."
    USE_GPU=0
elif [[ ! -x "${GPU_BIN}" ]]; then
    echo "[run] No hay binario de GPU (sin CUDA en build). Solo CPU."
    USE_GPU=0
elif ! command -v nvidia-smi >/dev/null 2>&1; then
    echo "[run] nvidia-smi no disponible: probablemente sin GPU accesible."
    echo "      Si lanzaste el contenedor sin '--gpus all', reintenta con GPU."
    # El binario existe; intentaremos usarlo igual, pero avisamos.
fi

if [[ "${USE_GPU}" -eq 1 ]] && command -v nvidia-smi >/dev/null 2>&1; then
    echo "[run] GPU detectada:"
    nvidia-smi --query-gpu=name,memory.total --format=csv,noheader || true
fi

# ---- 2. Barrido de benchmark ----
SWEEP_ARGS=(
    --cpu-bin build/mc_cpu
    --integrand "${INTEGRAND}" --dim "${DIM}"
    --nmin "${NMIN}" --nmax "${NMAX}" --npoints "${NPOINTS}"
    --repeats "${REPEATS}" --seed "${SEED}"
    --reduction "${REDUCTION}" --rng "${RNG}"
    --csv "${CSV}" --fresh
)
if [[ "${USE_GPU}" -eq 1 ]]; then
    SWEEP_ARGS+=(--gpu-bin "${GPU_BIN}")
else
    SWEEP_ARGS+=(--gpu-bin "__no_gpu__")
fi

echo "[run] Ejecutando barrido de benchmark..."
python3 analysis/benchmark_sweep.py "${SWEEP_ARGS[@]}"

# ---- 3. Graficas ----
echo "[run] Generando graficas..."
python3 analysis/plot_results.py --csv "${CSV}" --integrand "${INTEGRAND}" --dim "${DIM}" --outdir data || {
    echo "[run] Aviso: no se pudieron generar las graficas (¿faltan deps de Python?)."
}

echo "[done] Resultados en: ${CSV}"
echo "[done] Graficas PNG en: data/"
