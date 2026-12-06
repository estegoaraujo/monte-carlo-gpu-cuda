#pragma once

// =============================================================================
// integrands.hpp
//
// Funciones de prueba (integrandos) para la integracion Monte Carlo, con sus
// valores analiticos conocidos. Estas definiciones se comparten entre la
// implementacion de CPU (C++23, <random>) y la de GPU (CUDA/cuRAND).
//
// Para que el mismo codigo pueda compilarse con g++ (host) y con nvcc (device),
// las funciones se marcan con las macros MC_HOST_DEVICE. Cuando el archivo se
// compila con un compilador que NO es CUDA, las macros quedan vacias y todo se
// comporta como C++ normal.
// =============================================================================

#if defined(__CUDACC__)
  // Compilando con nvcc: habilitar ejecucion en host y device.
  #define MC_HOST_DEVICE __host__ __device__
  #define MC_INLINE __forceinline__
#else
  // Compilando con g++ (solo host).
  #define MC_HOST_DEVICE
  #define MC_INLINE inline
#endif

#include <cstddef>
#if !defined(__CUDACC__)
  #include <cmath> // std::sqrt, std::exp en compilacion de solo-host
#endif

namespace mc {

// Precision numerica por defecto del proyecto. Se usa double para evitar el
// error de redondeo al acumular millones de muestras (ver README). Se puede
// cambiar a float en tiempo de compilacion definiendo MC_USE_FLOAT.
#if defined(MC_USE_FLOAT)
using Real = float;
#else
using Real = double;
#endif

// Numero maximo de dimensiones soportadas para integrandos multidimensionales.
inline constexpr int kMaxDim = 16;

// Constante pi con suficientes digitos para double.
inline constexpr double kPi = 3.14159265358979323846;
inline constexpr double kE  = 2.71828182845904523536;

// -----------------------------------------------------------------------------
// Identificadores de los integrandos disponibles.
// -----------------------------------------------------------------------------
enum class Integrand {
    QuarterCircle, // 1D: 4*sqrt(1-x^2) en [0,1]  -> pi
    ExpX,          // 1D: e^x en [0,1]            -> e - 1
    SumCoords,     // dD: sum_i x_i en [0,1]^d    -> d/2
    UnitBall       // dD: indicador ||x|| <= 1 en [0,1]^d -> V_d / 2^d
};

// -----------------------------------------------------------------------------
// Volumen de la bola unidad en d dimensiones: V_d = pi^(d/2) / Gamma(d/2 + 1).
// Se calcula de forma iterativa para evitar depender de tgamma en device.
// Solo se usa en host (para el valor analitico de referencia de UnitBall).
// -----------------------------------------------------------------------------
inline double unit_ball_volume(int d) {
    // V_0 = 1, V_1 = 2, y la recurrencia V_d = (2*pi/d) * V_{d-2}.
    double v0 = 1.0;       // V_0
    double v1 = 2.0;       // V_1
    if (d == 0) return v0;
    if (d == 1) return v1;
    double vm2 = v0; // V_{k-2}
    double vm1 = v1; // V_{k-1}
    double vk = 0.0;
    for (int k = 2; k <= d; ++k) {
        vk = (2.0 * kPi / static_cast<double>(k)) * vm2;
        vm2 = vm1;
        vm1 = vk;
    }
    return vk;
}

// -----------------------------------------------------------------------------
// Dimension de cada integrando. Los 1D siempre son 1; los multidimensionales
// toman la dimension solicitada por el usuario.
// -----------------------------------------------------------------------------
MC_HOST_DEVICE MC_INLINE int integrand_dim(Integrand f, int requested_dim) {
    switch (f) {
        case Integrand::QuarterCircle: return 1;
        case Integrand::ExpX:          return 1;
        case Integrand::SumCoords:     return requested_dim;
        case Integrand::UnitBall:      return requested_dim;
    }
    return 1;
}

// -----------------------------------------------------------------------------
// Evaluacion del integrando en un punto x (arreglo de longitud dim) del
// hipercubo unidad [0,1]^dim. Devuelve el valor del integrando en ese punto.
//
// El estimador Monte Carlo del integral sobre [0,1]^dim es:
//     I ~ (1/N) * sum_{i=1}^{N} f(x_i)
// porque el volumen del dominio es 1.
// -----------------------------------------------------------------------------
MC_HOST_DEVICE MC_INLINE Real eval_integrand(Integrand f, const Real* x, int dim) {
    switch (f) {
        case Integrand::QuarterCircle: {
            // 4 * sqrt(1 - x^2) en [0,1]; integral = pi.
            Real xv = x[0];
            Real r = static_cast<Real>(1) - xv * xv;
            if (r < static_cast<Real>(0)) r = static_cast<Real>(0);
#if defined(__CUDACC__)
            return static_cast<Real>(4) * sqrt(r);
#else
            return static_cast<Real>(4) * std::sqrt(r);
#endif
        }
        case Integrand::ExpX: {
            // e^x en [0,1]; integral = e - 1.
#if defined(__CUDACC__)
            return exp(x[0]);
#else
            return std::exp(x[0]);
#endif
        }
        case Integrand::SumCoords: {
            // sum_i x_i en [0,1]^dim; integral = dim/2.
            Real s = static_cast<Real>(0);
            for (int i = 0; i < dim; ++i) s += x[i];
            return s;
        }
        case Integrand::UnitBall: {
            // Indicador de ||x|| <= 1 en [0,1]^dim (primer "octante").
            // integral = V_dim / 2^dim (fraccion de la bola en el cubo unidad,
            // que es 1/2^dim del volumen total de la bola centrada en 0).
            Real s = static_cast<Real>(0);
            for (int i = 0; i < dim; ++i) s += x[i] * x[i];
            return (s <= static_cast<Real>(1)) ? static_cast<Real>(1)
                                               : static_cast<Real>(0);
        }
    }
    return static_cast<Real>(0);
}

// -----------------------------------------------------------------------------
// Valor analitico exacto del integral, para validar el estimador y medir error.
// Solo se necesita en host.
// -----------------------------------------------------------------------------
inline double analytic_value(Integrand f, int dim) {
    switch (f) {
        case Integrand::QuarterCircle: return kPi;
        case Integrand::ExpX:          return kE - 1.0;
        case Integrand::SumCoords:     return static_cast<double>(dim) / 2.0;
        case Integrand::UnitBall: {
            // V_dim / 2^dim.
            double vol = unit_ball_volume(dim);
            double denom = 1.0;
            for (int i = 0; i < dim; ++i) denom *= 2.0;
            return vol / denom;
        }
    }
    return 0.0;
}

// -----------------------------------------------------------------------------
// Utilidades de nombre <-> enum para parsear argumentos de linea de comandos.
// Solo host.
// -----------------------------------------------------------------------------
inline const char* integrand_name(Integrand f) {
    switch (f) {
        case Integrand::QuarterCircle: return "quarter_circle";
        case Integrand::ExpX:          return "exp_x";
        case Integrand::SumCoords:     return "sum_coords";
        case Integrand::UnitBall:      return "unit_ball";
    }
    return "unknown";
}

} // namespace mc
