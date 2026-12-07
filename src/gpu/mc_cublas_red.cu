// =============================================================================
// mc_cublas_red.cu
//
// Reduccion (suma) de un arreglo de valores en device usando cuBLAS.
//
// Enfoque: la suma de todos los elementos de un vector v se obtiene como el
// producto escalar  v . ones  (dot product contra un vector de unos). cuBLAS
// ofrece cublasDdot / cublasSdot para esto, muy optimizados.
//
//     sum(v) = sum_i v_i = dot(v, 1)
//
// Esto se usa como alternativa a la reduccion manual en kernel (mc_curand.cu),
// para contrastar desempeno de la reduccion:
//   - baseline A: reduccion propia en CUDA (shared memory, dos fases).
//   - baseline B: cuBLAS dot (este archivo).
//   - (opcional) thrust::reduce, facil de anadir como tercer baseline.
//
// El tiempo del dot se mide con eventos CUDA y se devuelve por referencia para
// poder reportarlo aparte en el CSV / analisis.
//
// Nota de precision: aunque Real sea float, cuBLAS acumula el Sdot en float, lo
// que puede introducir error de redondeo para N grande. Por eso el proyecto usa
// double por defecto; la variante float queda disponible para el estudio del
// efecto de la precision.
// =============================================================================

#include "../common/integrands.hpp" // mc::Real (no estrictamente necesario aqui)

#include <cuda_runtime.h>
#include <cublas_v2.h>

#include <iostream>
#include <vector>

namespace {

#define CUDA_CHECK_RET(call)                                                  \
    do {                                                                      \
        cudaError_t _err = (call);                                            \
        if (_err != cudaSuccess) {                                            \
            std::cerr << "[cuBLAS reduce][CUDA] " << cudaGetErrorString(_err) \
                      << " en " << __FILE__ << ":" << __LINE__ << "\n";       \
            return false;                                                     \
        }                                                                     \
    } while (0)

#define CUBLAS_CHECK_RET(call)                                                \
    do {                                                                      \
        cublasStatus_t _st = (call);                                          \
        if (_st != CUBLAS_STATUS_SUCCESS) {                                   \
            std::cerr << "[cuBLAS reduce] estado cuBLAS=" << _st              \
                      << " en " << __FILE__ << ":" << __LINE__ << "\n";       \
            return false;                                                     \
        }                                                                     \
    } while (0)

// Rellena un arreglo en device con un valor constante.
template <typename T>
__global__ void fill_const_kernel(T* p, long long n, T value) {
    long long i = static_cast<long long>(blockIdx.x) * blockDim.x + threadIdx.x;
    long long stride = static_cast<long long>(gridDim.x) * blockDim.x;
    for (; i < n; i += stride) p[i] = value;
}

} // namespace

// -----------------------------------------------------------------------------
// Version double: suma de d_values[0..n) usando cublasDdot(v, ones).
// -----------------------------------------------------------------------------
bool cublas_sum_reduce(const double* d_values, long long n,
                       double& out_sum, float& time_reduce_ms) {
    out_sum = 0.0;
    time_reduce_ms = 0.0f;
    if (n <= 0) return true;

    double* d_ones = nullptr;
    CUDA_CHECK_RET(cudaMalloc(&d_ones, sizeof(double) * n));

    int threads = 256;
    long long blocks_ll = (n + threads - 1) / threads;
    int blocks = static_cast<int>(blocks_ll > 65535 ? 65535 : blocks_ll);
    fill_const_kernel<double><<<blocks, threads>>>(d_ones, n, 1.0);
    CUDA_CHECK_RET(cudaGetLastError());

    cublasHandle_t handle;
    CUBLAS_CHECK_RET(cublasCreate(&handle));

    cudaEvent_t e0, e1;
    CUDA_CHECK_RET(cudaEventCreate(&e0));
    CUDA_CHECK_RET(cudaEventCreate(&e1));

    double result = 0.0;
    CUDA_CHECK_RET(cudaEventRecord(e0));
    // cuBLAS maneja n como int; para N > INT_MAX habria que trocear.
    cublasStatus_t st = cublasDdot(handle, static_cast<int>(n),
                                   d_values, 1, d_ones, 1, &result);
    CUDA_CHECK_RET(cudaEventRecord(e1));
    if (st != CUBLAS_STATUS_SUCCESS) {
        std::cerr << "[cuBLAS reduce] cublasDdot fallo, estado=" << st << "\n";
        cudaFree(d_ones); cublasDestroy(handle);
        return false;
    }

    CUDA_CHECK_RET(cudaEventSynchronize(e1));
    CUDA_CHECK_RET(cudaEventElapsedTime(&time_reduce_ms, e0, e1));

    out_sum = result;

    cudaEventDestroy(e0); cudaEventDestroy(e1);
    cublasDestroy(handle);
    CUDA_CHECK_RET(cudaFree(d_ones));
    return true;
}

// -----------------------------------------------------------------------------
// Version float: suma de d_values[0..n) usando cublasSdot(v, ones).
// El resultado se promueve a double al devolverlo.
// -----------------------------------------------------------------------------
bool cublas_sum_reduce(const float* d_values, long long n,
                       double& out_sum, float& time_reduce_ms) {
    out_sum = 0.0;
    time_reduce_ms = 0.0f;
    if (n <= 0) return true;

    float* d_ones = nullptr;
    CUDA_CHECK_RET(cudaMalloc(&d_ones, sizeof(float) * n));

    int threads = 256;
    long long blocks_ll = (n + threads - 1) / threads;
    int blocks = static_cast<int>(blocks_ll > 65535 ? 65535 : blocks_ll);
    fill_const_kernel<float><<<blocks, threads>>>(d_ones, n, 1.0f);
    CUDA_CHECK_RET(cudaGetLastError());

    cublasHandle_t handle;
    CUBLAS_CHECK_RET(cublasCreate(&handle));

    cudaEvent_t e0, e1;
    CUDA_CHECK_RET(cudaEventCreate(&e0));
    CUDA_CHECK_RET(cudaEventCreate(&e1));

    float result = 0.0f;
    CUDA_CHECK_RET(cudaEventRecord(e0));
    cublasStatus_t st = cublasSdot(handle, static_cast<int>(n),
                                   d_values, 1, d_ones, 1, &result);
    CUDA_CHECK_RET(cudaEventRecord(e1));
    if (st != CUBLAS_STATUS_SUCCESS) {
        std::cerr << "[cuBLAS reduce] cublasSdot fallo, estado=" << st << "\n";
        cudaFree(d_ones); cublasDestroy(handle);
        return false;
    }

    CUDA_CHECK_RET(cudaEventSynchronize(e1));
    CUDA_CHECK_RET(cudaEventElapsedTime(&time_reduce_ms, e0, e1));

    out_sum = static_cast<double>(result);

    cudaEventDestroy(e0); cudaEventDestroy(e1);
    cublasDestroy(handle);
    CUDA_CHECK_RET(cudaFree(d_ones));
    return true;
}
