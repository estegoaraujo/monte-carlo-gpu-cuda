# =============================================================================
# CMakeLists.txt  -  Monte Carlo en GPU (CUDA/cuRAND) vs CPU (<random>, C++23)
#
# Objetivos (targets):
#   - mc_cpu        : version CPU en C++23, release.
#   - mc_cpu_asan   : version CPU con -fsanitize=address,undefined (correctitud).
#   - mc_curand     : version GPU con CUDA/cuRAND/cuBLAS (solo si hay CUDA).
#
# Diseno "compila sin GPU": si no se encuentra el toolkit de CUDA, se construye
# solo la parte de CPU y se emite un aviso, para que el proyecto siga siendo
# compilable y testeable en maquinas sin GPU. En la maquina del profesor (con
# nvidia/cuda + nvcc) se construye todo automaticamente.
#
# Uso tipico:
#   cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
#   cmake --build build -j
#
# Precision float (opcional, para el estudio float vs double):
#   cmake -S . -B build -DMC_USE_FLOAT=ON
# =============================================================================
cmake_minimum_required(VERSION 3.18)

project(monte_carlo_gpu_cuda LANGUAGES CXX)

# ---- Opciones ----
option(MC_USE_FLOAT "Usar precision float en lugar de double" OFF)
option(MC_ENABLE_CUDA "Intentar compilar la parte de GPU (CUDA)" ON)

# Arquitecturas CUDA objetivo (ajusta a tu GPU; 70=Volta,75=Turing/GTX16xx,
# 80=Ampere A100,86=Ampere RTX30,89=Ada RTX40,90=Hopper).
# Se puede sobreescribir al configurar, p.ej. para una GTX 1650 (Turing, sm_75):
#   cmake -S . -B build -DCMAKE_CUDA_ARCHITECTURES=75
# Compilar solo para tu arquitectura acelera el build y reduce el binario.
set(CMAKE_CUDA_ARCHITECTURES "70;75;80;86;89" CACHE STRING "CUDA archs")

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

# Definicion compartida de precision.
set(MC_PRECISION_DEFS "")
if(MC_USE_FLOAT)
    list(APPEND MC_PRECISION_DEFS MC_USE_FLOAT)
endif()

# -----------------------------------------------------------------------------
# Target: mc_cpu  (release)
# -----------------------------------------------------------------------------
add_executable(mc_cpu src/cpu/mc_cpu.cpp)
target_compile_features(mc_cpu PRIVATE cxx_std_23)
target_compile_options(mc_cpu PRIVATE -O3 -Wall -Wextra)
target_compile_definitions(mc_cpu PRIVATE ${MC_PRECISION_DEFS})

# -----------------------------------------------------------------------------
# Target: mc_cpu_asan  (AddressSanitizer + UndefinedBehaviorSanitizer)
# Requisito del proyecto: verificar la CPU con -fsanitize=address,undefined.
# -----------------------------------------------------------------------------
add_executable(mc_cpu_asan src/cpu/mc_cpu.cpp)
target_compile_features(mc_cpu_asan PRIVATE cxx_std_23)
target_compile_options(mc_cpu_asan PRIVATE
    -O1 -g -fno-omit-frame-pointer
    -fsanitize=address,undefined -Wall -Wextra)
target_link_options(mc_cpu_asan PRIVATE -fsanitize=address,undefined)
target_compile_definitions(mc_cpu_asan PRIVATE ${MC_PRECISION_DEFS})

# -----------------------------------------------------------------------------
# Parte GPU: solo si CUDA esta disponible.
# -----------------------------------------------------------------------------
if(MC_ENABLE_CUDA)
    include(CheckLanguage)
    check_language(CUDA)
    if(CMAKE_CUDA_COMPILER)
        enable_language(CUDA)
        # El codigo .cu (host+device) se compila con nvcc en C++20. NO se usa
        # C++23 aqui: forzar -std=c++23 solo en el host mientras el device va en
        # un estandar menor hace que nvcc tropiece con construcciones C++23 de
        # los headers del sistema de g++-13 (if consteval, char8_t, 0.0bf16...).
        # C++20 lo soporta nvcc 12.4 de forma coherente para host y device.
        #
        # Nota: no usamos la propiedad CMAKE_CUDA_STANDARD=20 porque el CMake de
        # Ubuntu 22.04 (3.22) no conoce el dialecto "CUDA20" y falla al generar.
        # En su lugar pasamos -std=c++20 directamente a nvcc, que si lo soporta.
        # (Si se usa CMake >= 3.25 tambien funcionaria la propiedad.)

        find_package(CUDAToolkit REQUIRED)   # provee curand y cublas

        add_executable(mc_curand
            src/gpu/mc_curand.cu
            src/gpu/mc_cublas_red.cu)
        set_target_properties(mc_curand PROPERTIES
            CUDA_SEPARABLE_COMPILATION ON)
        target_compile_definitions(mc_curand PRIVATE ${MC_PRECISION_DEFS})
        # Estandar C++20 para la compilacion CUDA, via flag directo a nvcc.
        target_compile_options(mc_curand PRIVATE
            $<$<COMPILE_LANGUAGE:CUDA>:-std=c++20>)
        target_link_libraries(mc_curand PRIVATE
            CUDA::curand
            CUDA::cublas
            CUDA::cudart)
        message(STATUS "CUDA encontrado: se construira el target GPU 'mc_curand'.")
    else()
        message(WARNING
            "CUDA no encontrado: se omite 'mc_curand'. "
            "Solo se construyen los targets de CPU (mc_cpu, mc_cpu_asan). "
            "En una maquina con nvcc + GPU se construira la parte GPU.")
    endif()
else()
    message(STATUS "MC_ENABLE_CUDA=OFF: parte GPU desactivada explicitamente.")
endif()

# -----------------------------------------------------------------------------
# Resumen de configuracion.
# -----------------------------------------------------------------------------
message(STATUS "-----------------------------------------------------")
message(STATUS "Proyecto 30: Monte Carlo GPU (CUDA/cuRAND) vs CPU")
message(STATUS "  Build type : ${CMAKE_BUILD_TYPE}")
if(MC_USE_FLOAT)
    message(STATUS "  Precision  : float (MC_USE_FLOAT=ON)")
else()
    message(STATUS "  Precision  : double (MC_USE_FLOAT=OFF)")
endif()
message(STATUS "  C++ std    : ${CMAKE_CXX_STANDARD}")
message(STATUS "-----------------------------------------------------")
