// =============================================================================
// mc_curand.cu
//
// Implementacion paralela en GPU de la integracion numerica por Monte Carlo,
// usando CUDA y cuRAND (generacion de numeros pseudoaleatorios en el device).
//
// Idea general:
//   1. Cada hilo CUDA mantiene su propio estado de generador cuRAND (Philox o
//      XORWOW) y procesa un subconjunto de las N muestras (grid-stride loop).
//   2. Cada hilo genera un punto x en [0,1]^d, evalua f(x) y acumula localmente.
//   3. Reduccion de las sumas parciales:
//        - "kernel": reduccion en dos fases dentro del propio kernel +
//           reduccion final de los bloques (sin cuBLAS).
//        - "cublas": se escribe f(x_i) a un arreglo en device y se reduce con
//           cublas?dot contra un vector de unos (ver mc_cublas_red.cu).
//
// Medicion de tiempos con eventos CUDA (cudaEvent_t), separando:
//   - time_compute: generacion + evaluacion + reduccion en device.
//   - time_h2d:     transferencias host->device (setup; aqui minimo).
//   - time_d2h:     transferencias device->host (traer resultado parcial).
//   - time_total:   lo que define el umbral de speedup frente a CPU.
//
// El objetivo del proyecto es hallar el N a partir del cual este tiempo total
// (incluyendo transferencias) supera en velocidad a la version de CPU.
//
// Uso:
//   mc_curand --integrand quarter_circle --dim 1 --N 1000000 --seed 42 \
//             --rng philox --reduction kernel --csv data/results.csv --append
//
// Nota: este archivo requiere nvcc + una GPU NVIDIA para compilar y ejecutar.
// La parte de reduccion con cuBLAS vive en mc_cublas_red.cu y se enlaza aparte.
// =============================================================================

#include "../common/integrands.hpp"
#include "../common/timer_csv.hpp"

#include <cuda_runtime.h>
#include <curand_kernel.h>

#include <string>
#include <string_view>
#include <vector>
#include <cmath>
#include <cstdlib>
#include <cstdint>
#include <iostream>
#include <optional>

// Declarada en mc_cublas_red.cu: reduce con cuBLAS un arreglo de valores en
// device (suma de todos los elementos) y devuelve la suma en host.
// Devuelve true si tuvo exito. time_reduce_ms recibe el tiempo del dot.
extern bool cublas_sum_reduce(const double* d_values, long long n,
                              double& out_sum, float& time_reduce_ms);
extern bool cublas_sum_reduce(const float* d_values, long long n,
                              double& out_sum, float& time_reduce_ms);

// -----------------------------------------------------------------------------
// Macro de verificacion de errores CUDA.
// -----------------------------------------------------------------------------
#define CUDA_CHECK(call)                                                      \
    do {                                                                      \
        cudaError_t _err = (call);                                            \
        if (_err != cudaSuccess) {                                            \
            std::cerr << "[CUDA] Error " << cudaGetErrorString(_err)          \
                      << " en " << __FILE__ << ":" << __LINE__ << "\n";       \
            std::exit(EXIT_FAILURE);                                          \
        }                                                                     \
    } while (0)

namespace {

enum class RngKind { Philox, XorWow };
enum class ReductionKind { Kernel, Cublas };

struct Config {
    mc::Integrand integrand = mc::Integrand::QuarterCircle;
    int dim = 1;
    long long N = 1'000'000;
    unsigned long long seed = 42ULL;
    std::string csv_path = "data/results.csv";
    bool append = true;
    bool quiet = false;
    RngKind rng = RngKind::Philox;
    ReductionKind reduction = ReductionKind::Kernel;
    int threads_per_block = 256;
    int blocks = 0; // 0 = autodeterminar segun la GPU
};

// Numero de hilos por bloque usado en la reduccion en memoria compartida.
constexpr int kReduceThreads = 256;

} // namespace

// =============================================================================
// Kernels
// =============================================================================

// Inicializa un estado cuRAND por hilo. Usamos subsecuencias distintas por hilo
// (mismo seed, distinta subsecuencia) para independencia estadistica.
template <typename StateT>
__global__ void init_rng_kernel(StateT* states, unsigned long long seed,
                                int total_threads) {
    int tid = blockIdx.x * blockDim.x + threadIdx.x;
    if (tid < total_threads) {
        // offset 0; cada hilo es una subsecuencia independiente.
        curand_init(seed, static_cast<unsigned long long>(tid), 0, &states[tid]);
    }
}

// Genera un uniforme [0,1) en la precision Real desde un estado dado.
template <typename StateT>
__device__ __forceinline__ mc::Real next_uniform(StateT* st) {
#if defined(MC_USE_FLOAT)
    return curand_uniform(st);          // (0,1], float
#else
    return curand_uniform_double(st);   // (0,1], double
#endif
}

// Kernel principal: cada hilo evalua un subconjunto de muestras (grid-stride),
// acumula f(x) localmente, y el bloque reduce a una suma parcial por bloque.
// Las sumas parciales por bloque se guardan en d_block_sums.
template <typename StateT>
__global__ void mc_eval_kernel(StateT* states,
                               mc::Integrand integrand,
                               int dim,
                               long long N,
                               double* d_block_sums) {
    extern __shared__ double sdata[];
    const int tid = blockIdx.x * blockDim.x + threadIdx.x;
    const int stride = gridDim.x * blockDim.x;
    const int lane = threadIdx.x;

    StateT local_state = states[tid];

    double thread_sum = 0.0;
    mc::Real x[mc::kMaxDim];

    for (long long i = tid; i < N; i += stride) {
        for (int d = 0; d < dim; ++d) x[d] = next_uniform(&local_state);
        thread_sum += static_cast<double>(mc::eval_integrand(integrand, x, dim));
    }

    // Guardar estado actualizado (por si se reutiliza) y reducir en el bloque.
    states[tid] = local_state;

    sdata[lane] = thread_sum;
    __syncthreads();

    for (int s = blockDim.x / 2; s > 0; s >>= 1) {
        if (lane < s) sdata[lane] += sdata[lane + s];
        __syncthreads();
    }
    if (lane == 0) d_block_sums[blockIdx.x] = sdata[0];
}

// Variante que, ademas de acumular, escribe cada f(x_i) a un arreglo en device
// (d_values) para poder reducir luego con cuBLAS. Usada cuando reduction=cublas.
// Nota: requiere memoria O(N) en device; valido para N moderados.
template <typename StateT>
__global__ void mc_eval_store_kernel(StateT* states,
                                     mc::Integrand integrand,
                                     int dim,
                                     long long N,
                                     mc::Real* d_values) {
    const int tid = blockIdx.x * blockDim.x + threadIdx.x;
    const int stride = gridDim.x * blockDim.x;
    StateT local_state = states[tid];
    mc::Real x[mc::kMaxDim];
    for (long long i = tid; i < N; i += stride) {
        for (int d = 0; d < dim; ++d) x[d] = next_uniform(&local_state);
        d_values[i] = mc::eval_integrand(integrand, x, dim);
    }
    states[tid] = local_state;
}

// Reduccion final de las sumas por bloque (pocos elementos) en un solo bloque.
__global__ void reduce_block_sums_kernel(const double* d_block_sums,
                                         int num_blocks,
                                         double* d_result) {
    extern __shared__ double sdata[];
    const int lane = threadIdx.x;
    double v = 0.0;
    for (int i = lane; i < num_blocks; i += blockDim.x) v += d_block_sums[i];
    sdata[lane] = v;
    __syncthreads();
    for (int s = blockDim.x / 2; s > 0; s >>= 1) {
        if (lane < s) sdata[lane] += sdata[lane + s];
        __syncthreads();
    }
    if (lane == 0) *d_result = sdata[0];
}

// =============================================================================
// Driver en host
// =============================================================================
namespace {

[[noreturn]] void usage_and_exit(const char* prog, int code) {
    std::cerr <<
        "Uso: " << prog << " [opciones]\n"
        "  --integrand <quarter_circle|exp_x|sum_coords|unit_ball>\n"
        "  --dim <int>\n"
        "  --N <long long>\n"
        "  --seed <uint64>\n"
        "  --rng <philox|xorwow>\n"
        "  --reduction <kernel|cublas>\n"
        "  --threads <int>   hilos por bloque, se redondea a potencia de 2 en [32,1024] (def 256)\n"
        "  --blocks <int>    numero de bloques (0 = auto)\n"
        "  --csv <ruta>\n"
        "  --append | --no-append\n"
        "  --quiet\n"
        "  --help\n";
    std::exit(code);
}

std::optional<mc::Integrand> parse_integrand(std::string_view s) {
    if (s == "quarter_circle") return mc::Integrand::QuarterCircle;
    if (s == "exp_x")          return mc::Integrand::ExpX;
    if (s == "sum_coords")     return mc::Integrand::SumCoords;
    if (s == "unit_ball")      return mc::Integrand::UnitBall;
    return std::nullopt;
}

Config parse_args(int argc, char** argv) {
    Config cfg;
    auto need_value = [&](int& i) -> std::string_view {
        if (i + 1 >= argc) usage_and_exit(argv[0], 2);
        return argv[++i];
    };
    for (int i = 1; i < argc; ++i) {
        std::string_view a = argv[i];
        if (a == "--integrand") {
            auto f = parse_integrand(need_value(i));
            if (!f) { std::cerr << "Integrando desconocido.\n"; usage_and_exit(argv[0], 2); }
            cfg.integrand = *f;
        } else if (a == "--dim") {
            cfg.dim = std::atoi(std::string(need_value(i)).c_str());
        } else if (a == "--N") {
            cfg.N = std::atoll(std::string(need_value(i)).c_str());
        } else if (a == "--seed") {
            cfg.seed = std::strtoull(std::string(need_value(i)).c_str(), nullptr, 10);
        } else if (a == "--rng") {
            auto v = need_value(i);
            if (v == "philox") cfg.rng = RngKind::Philox;
            else if (v == "xorwow") cfg.rng = RngKind::XorWow;
            else { std::cerr << "RNG desconocido.\n"; usage_and_exit(argv[0], 2); }
        } else if (a == "--reduction") {
            auto v = need_value(i);
            if (v == "kernel") cfg.reduction = ReductionKind::Kernel;
            else if (v == "cublas") cfg.reduction = ReductionKind::Cublas;
            else { std::cerr << "Reduccion desconocida.\n"; usage_and_exit(argv[0], 2); }
        } else if (a == "--threads") {
            cfg.threads_per_block = std::atoi(std::string(need_value(i)).c_str());
        } else if (a == "--blocks") {
            cfg.blocks = std::atoi(std::string(need_value(i)).c_str());
        } else if (a == "--csv") {
            cfg.csv_path = std::string(need_value(i));
        } else if (a == "--append") {
            cfg.append = true;
        } else if (a == "--no-append") {
            cfg.append = false;
        } else if (a == "--quiet") {
            cfg.quiet = true;
        } else if (a == "--help" || a == "-h") {
            usage_and_exit(argv[0], 0);
        } else {
            std::cerr << "Argumento no reconocido: " << a << "\n";
            usage_and_exit(argv[0], 2);
        }
    }
    if (cfg.dim < 1) cfg.dim = 1;
    if (cfg.dim > mc::kMaxDim) cfg.dim = mc::kMaxDim;
    if (cfg.N < 1) cfg.N = 1;
    // La reduccion en memoria compartida asume blockDim potencia de 2. Ajustamos
    // threads_per_block a la potencia de 2 mas cercana en [32, 1024].
    {
        int t = cfg.threads_per_block;
        if (t < 32) t = 32;
        if (t > 1024) t = 1024;
        int p = 32;
        while (p < t) p <<= 1;        // primera potencia de 2 >= t
        if (p > 1024) p = 1024;
        cfg.threads_per_block = p;
    }
    return cfg;
}

const char* rng_name(RngKind r) { return r == RngKind::Philox ? "philox" : "xorwow"; }

// Lanza el pipeline completo para un tipo de estado cuRAND concreto.
template <typename StateT>
double run_with_state(const Config& cfg, int grid_blocks, int block_threads,
                      float& t_compute_ms, float& t_h2d_ms, float& t_d2h_ms,
                      const char*& reduction_label) {
    const int total_threads = grid_blocks * block_threads;
    const int dim = mc::integrand_dim(cfg.integrand, cfg.dim);

    // Eventos CUDA para medir tiempos.
    cudaEvent_t ev_h2d0, ev_h2d1, ev_c0, ev_c1, ev_d2h0, ev_d2h1;
    CUDA_CHECK(cudaEventCreate(&ev_h2d0)); CUDA_CHECK(cudaEventCreate(&ev_h2d1));
    CUDA_CHECK(cudaEventCreate(&ev_c0));   CUDA_CHECK(cudaEventCreate(&ev_c1));
    CUDA_CHECK(cudaEventCreate(&ev_d2h0)); CUDA_CHECK(cudaEventCreate(&ev_d2h1));

    // ---- Setup / H2D: reservar e inicializar estados cuRAND en device. ----
    StateT* d_states = nullptr;
    CUDA_CHECK(cudaMalloc(&d_states, sizeof(StateT) * total_threads));

    CUDA_CHECK(cudaEventRecord(ev_h2d0));
    init_rng_kernel<StateT><<<grid_blocks, block_threads>>>(d_states, cfg.seed, total_threads);
    CUDA_CHECK(cudaGetLastError());
    CUDA_CHECK(cudaEventRecord(ev_h2d1));

    double host_sum = 0.0;

    if (cfg.reduction == ReductionKind::Kernel) {
        reduction_label = "curand_kernel";
        double* d_block_sums = nullptr;
        double* d_result = nullptr;
        CUDA_CHECK(cudaMalloc(&d_block_sums, sizeof(double) * grid_blocks));
        CUDA_CHECK(cudaMalloc(&d_result, sizeof(double)));

        // ---- Compute: evaluacion + reduccion por bloque + reduccion final ----
        CUDA_CHECK(cudaEventRecord(ev_c0));
        size_t shmem = sizeof(double) * block_threads;
        mc_eval_kernel<StateT><<<grid_blocks, block_threads, shmem>>>(
            d_states, cfg.integrand, dim, cfg.N, d_block_sums);
        CUDA_CHECK(cudaGetLastError());

        size_t shmem2 = sizeof(double) * kReduceThreads;
        reduce_block_sums_kernel<<<1, kReduceThreads, shmem2>>>(
            d_block_sums, grid_blocks, d_result);
        CUDA_CHECK(cudaGetLastError());
        CUDA_CHECK(cudaEventRecord(ev_c1));

        // ---- D2H: traer la suma total (un solo double) ----
        CUDA_CHECK(cudaEventRecord(ev_d2h0));
        CUDA_CHECK(cudaMemcpy(&host_sum, d_result, sizeof(double), cudaMemcpyDeviceToHost));
        CUDA_CHECK(cudaEventRecord(ev_d2h1));

        CUDA_CHECK(cudaFree(d_block_sums));
        CUDA_CHECK(cudaFree(d_result));
    } else {
        reduction_label = "cublas";
        // Guardar f(x_i) en device y reducir con cuBLAS (dot con unos).
        mc::Real* d_values = nullptr;
        CUDA_CHECK(cudaMalloc(&d_values, sizeof(mc::Real) * cfg.N));

        CUDA_CHECK(cudaEventRecord(ev_c0));
        mc_eval_store_kernel<StateT><<<grid_blocks, block_threads>>>(
            d_states, cfg.integrand, dim, cfg.N, d_values);
        CUDA_CHECK(cudaGetLastError());

        float t_reduce = 0.0f;
        bool ok = cublas_sum_reduce(d_values, cfg.N, host_sum, t_reduce);
        if (!ok) {
            std::cerr << "[mc_curand] cuBLAS reduce fallo.\n";
            std::exit(EXIT_FAILURE);
        }
        CUDA_CHECK(cudaEventRecord(ev_c1));

        // No hay D2H masivo: cuBLAS devuelve el escalar.
        CUDA_CHECK(cudaEventRecord(ev_d2h0));
        CUDA_CHECK(cudaEventRecord(ev_d2h1));

        CUDA_CHECK(cudaFree(d_values));
    }

    CUDA_CHECK(cudaDeviceSynchronize());

    CUDA_CHECK(cudaEventElapsedTime(&t_h2d_ms, ev_h2d0, ev_h2d1));
    CUDA_CHECK(cudaEventElapsedTime(&t_compute_ms, ev_c0, ev_c1));
    CUDA_CHECK(cudaEventElapsedTime(&t_d2h_ms, ev_d2h0, ev_d2h1));

    CUDA_CHECK(cudaFree(d_states));
    cudaEventDestroy(ev_h2d0); cudaEventDestroy(ev_h2d1);
    cudaEventDestroy(ev_c0);   cudaEventDestroy(ev_c1);
    cudaEventDestroy(ev_d2h0); cudaEventDestroy(ev_d2h1);

    return host_sum;
}

} // namespace

int main(int argc, char** argv) {
    const Config cfg = parse_args(argc, argv);

    // Determinar geometria del grid.
    int dev = 0;
    CUDA_CHECK(cudaGetDevice(&dev));
    cudaDeviceProp prop{};
    CUDA_CHECK(cudaGetDeviceProperties(&prop, dev));

    int block_threads = cfg.threads_per_block;
    int grid_blocks = cfg.blocks;
    if (grid_blocks <= 0) {
        // Un numero de bloques proporcional a los SMs, acotado para no exceder
        // la memoria de estados ni crear mas hilos que muestras.
        grid_blocks = prop.multiProcessorCount * 32;
        long long max_blocks_by_N =
            (cfg.N + block_threads - 1) / block_threads;
        if (grid_blocks > max_blocks_by_N)
            grid_blocks = static_cast<int>(max_blocks_by_N);
        if (grid_blocks < 1) grid_blocks = 1;
    }

    const int dim = mc::integrand_dim(cfg.integrand, cfg.dim);
    const double analytic = mc::analytic_value(cfg.integrand, dim);

    float t_compute = 0.0f, t_h2d = 0.0f, t_d2h = 0.0f;
    const char* reduction_label = "curand_kernel";

    double sum = 0.0;
    if (cfg.rng == RngKind::Philox) {
        sum = run_with_state<curandStatePhilox4_32_10_t>(
            cfg, grid_blocks, block_threads, t_compute, t_h2d, t_d2h, reduction_label);
    } else {
        sum = run_with_state<curandStateXORWOW_t>(
            cfg, grid_blocks, block_threads, t_compute, t_h2d, t_d2h, reduction_label);
    }

    const double estimate = sum / static_cast<double>(cfg.N);
    const double abs_err = std::fabs(estimate - analytic);
    const double rel_err = (analytic != 0.0) ? abs_err / std::fabs(analytic) : abs_err;
    const double total_ms =
        static_cast<double>(t_h2d) + static_cast<double>(t_compute) +
        static_cast<double>(t_d2h);

    mc::CsvWriter writer(cfg.csv_path, cfg.append);
    if (writer.ok()) {
        mc::BenchRow row;
        row.device = "gpu";
        row.integrand = mc::integrand_name(cfg.integrand);
        row.dim = dim;
        row.N = cfg.N;
#if defined(MC_USE_FLOAT)
        row.precision = "float";
#else
        row.precision = "double";
#endif
        row.estimate = estimate;
        row.analytic = analytic;
        row.abs_error = abs_err;
        row.rel_error = rel_err;
        row.time_compute_ms = t_compute;
        row.time_h2d_ms = t_h2d;
        row.time_d2h_ms = t_d2h;
        row.time_total_ms = total_ms;
        row.reduction = reduction_label;
        row.seed = cfg.seed;
        writer.write_row(row);
    }

    if (!cfg.quiet) {
        std::cout.setf(std::ios::fixed);
        std::cout.precision(10);
        std::cout << "[GPU] integrand=" << mc::integrand_name(cfg.integrand)
                  << " dim=" << dim << " N=" << cfg.N
                  << " rng=" << rng_name(cfg.rng)
                  << " reduction=" << reduction_label
                  << "\n      grid=" << grid_blocks << "x" << block_threads
                  << " (SMs=" << prop.multiProcessorCount << ")"
                  << "\n      estimate=" << estimate << " analytic=" << analytic
                  << "\n      abs_err=" << abs_err << " rel_err=" << rel_err
                  << "\n      time_h2d=" << t_h2d << " ms"
                  << " time_compute=" << t_compute << " ms"
                  << " time_d2h=" << t_d2h << " ms"
                  << "\n      time_total=" << total_ms << " ms\n";
    }

    return 0;
}
