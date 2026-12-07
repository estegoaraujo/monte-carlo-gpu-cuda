# =============================================================================
# Dockerfile  -  Proyecto 30: Monte Carlo en GPU (CUDA/cuRAND) vs CPU (C++23)
#
# Imagen base oficial de NVIDIA con el toolkit de CUDA (nvcc, cuRAND, cuBLAS)
# sobre Ubuntu 22.04. Incluye un compilador de host con soporte C++23 (g++-13)
# y las dependencias de Python para el analisis.
#
# El contenedor construye todo con CMake:
#   - mc_cpu, mc_cpu_asan (siempre)
#   - mc_curand           (si el build ve el toolkit CUDA; aqui siempre lo ve)
#
# -----------------------------------------------------------------------------
# COMO EVALUAR (resumen, ver README.md para el detalle):
#
#   # 1. Construir la imagen
#   docker build -t mc-gpu -f docker/Dockerfile .
#
#   # 2a. Ejecutar CON GPU (requiere nvidia-container-toolkit en el host):
#   docker run --rm --gpus all mc-gpu
#
#   # 2b. Ejecutar SIN GPU (solo demuestra la parte CPU; la GPU se omite):
#   docker run --rm mc-gpu bash -lc './docker/build_and_run.sh --cpu-only'
#
# Por defecto el CMD corre el script build_and_run.sh, que compila (si hace
# falta), ejecuta el barrido y genera las graficas en /work/data.
# =============================================================================

# devel trae nvcc + headers de cuRAND/cuBLAS (runtime solo no basta para compilar).
FROM nvidia/cuda:12.4.1-devel-ubuntu22.04

# Evitar prompts interactivos de apt.
ENV DEBIAN_FRONTEND=noninteractive

# Variables para que el runtime de NVIDIA exponga la GPU dentro del contenedor.
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=compute,utility

# -----------------------------------------------------------------------------
# Dependencias del sistema:
#   - build-essential, cmake, ninja : compilacion
#   - g++-13                         : host compiler con C++23 completo
#   - python3 + pip + libs          : scripts de analisis (numpy/pandas/matplotlib)
#   - git                           : conveniencia
#
# Ubuntu 22.04 (jammy) no trae g++-13/gcc-13 en sus repos por defecto, asi que
# anadimos el PPA ubuntu-toolchain-r/test, que si los provee para jammy.
# -----------------------------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
        software-properties-common \
        gnupg \
        ca-certificates \
    && add-apt-repository -y ppa:ubuntu-toolchain-r/test \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        cmake \
        ninja-build \
        python3 \
        python3-pip \
        git \
    && apt-get install -y \
        gcc-13 \
        g++-13 \
    && rm -rf /var/lib/apt/lists/*

# Usar g++-13 / gcc-13 como compiladores por defecto (C++23 completo).
RUN update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-13 100 \
    && update-alternatives --install /usr/bin/g++ g++ /usr/bin/g++-13 100

# Dependencias de Python para el analisis (graficas y tablas).
RUN pip3 install --no-cache-dir numpy pandas matplotlib

# -----------------------------------------------------------------------------
# Copiar el proyecto y compilar.
# -----------------------------------------------------------------------------
WORKDIR /work
COPY . /work

# Asegurar que los scripts son ejecutables.
RUN chmod +x docker/build_and_run.sh analysis/*.py || true

# Compilacion en tiempo de build (asi el contenedor arranca listo). Si por
# alguna razon se quisiera recompilar en runtime, build_and_run.sh lo hace.
# Nota: la compilacion de CUDA no requiere GPU presente, solo el toolkit.
# Arquitectura(s) CUDA para las que compilar. Por defecto compilamos para VARIAS
# arquitecturas (Turing, Ampere y Ada) para que el binario funcione en casi
# cualquier GPU NVIDIA moderna sin que el evaluador tenga que saber su modelo:
#   75 = Turing  (GTX 16xx, RTX 20xx)   80 = Ampere A100
#   86 = Ampere  (RTX 30xx)             89 = Ada (RTX 40xx)
# Esto hace el build un poco mas lento pero evita el error
# "no kernel image is available for execution on the device" en otras GPUs.
# Para acelerar el build a una sola arquitectura concreta, pasar --build-arg:
#   docker build --build-arg CUDA_ARCH=75 -t mc-gpu -f docker/Dockerfile .   # solo tu GPU
# Para una GPU muy nueva (Hopper=90) o muy vieja (Volta=70), usar su valor.
ARG CUDA_ARCH="75;80;86;89"
# Precision numerica: double por defecto. Para compilar en float (estudio de
# precision float vs double), pasar --build-arg MC_FLOAT=ON:
#   docker build --build-arg MC_FLOAT=ON -t mc-gpu-float -f docker/Dockerfile .
ARG MC_FLOAT=OFF
RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CUDA_HOST_COMPILER=g++-13 \
        -DCMAKE_CUDA_ARCHITECTURES=${CUDA_ARCH} \
        -DMC_USE_FLOAT=${MC_FLOAT} \
    && cmake --build build -j

# Punto de entrada: ejecuta el flujo completo (barrido + graficas).
# Se puede sobreescribir el comando al hacer `docker run ... <otro comando>`.
CMD ["bash", "docker/build_and_run.sh"]
