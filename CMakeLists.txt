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

# IMPORTANTE: no fijamos CMAKE_CXX_STANDARD a nivel global. Con CMake 3.22
# (Ubuntu 22.04), un estandar global de C++23 se propaga al target CUDA como
# dialecto "CUDA23", que esa version de CMake no conoce, y la generacion falla.
# En su lugar, cada target CPU pide C++23 por separado via target_compile_features
# (cxx_std_23), y el target CUDA fija su propio estandar (C++20 para nvcc).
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
        # Estandar C++ para los .cu: lo pasamos como flag CRUDO a nvcc
        # (-std=c++17), NO con la propiedad CUDA_STANDARD. Motivo: el CMake 3.22
        # de Ubuntu 22.04 no sabe traducir los dialectos CUDA17/CUDA20/CUDA23 a
        # un flag y aborta la generacion ("does not know the compile flags...").
        # Pasando el flag directo evitamos por completo ese mecanismo.
        #
        # Usamos C++17 (el default de nvcc 12.4) porque es suficiente para los
        # .cu y no arrastra construcciones nuevas de los headers de g++-13. El
        # error de headers que vimos antes NO era por C++17, sino por forzar
        # -std=c++23 solo en el host; eso ya se elimino. El target CPU sigue en
        # C++23 por su cuenta (target_compile_features mas arriba).

        find_package(CUDAToolkit REQUIRED)   # provee curand y cublas

        add_executable(mc_curand
            src/gpu/mc_curand.cu
            src/gpu/mc_cublas_red.cu)
        set_target_properties(mc_curand PROPERTIES
            CUDA_SEPARABLE_COMPILATION ON)
        target_compile_definitions(mc_curand PRIVATE ${MC_PRECISION_DEFS})
        # Flag de estandar directo a nvcc (sin la propiedad CUDA_STANDARD).
        target_compile_options(mc_curand PRIVATE
            $<$<COMPILE_LANGUAGE:CUDA>:-std=c++17>)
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
message(STATUS "  C++ std    : CPU=C++23, CUDA=C++20")
message(STATUS "-----------------------------------------------------")
