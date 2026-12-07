#pragma once

// =============================================================================
// timer_csv.hpp
//
// Utilidades de medicion de tiempo (en host) y escritura de resultados a CSV.
// La parte de GPU mide ademas con eventos CUDA (cudaEvent_t) por separado:
//   - tiempo de computo/generacion
//   - tiempo de transferencias host<->device (cudaMemcpy)
// Esos tiempos de device se recogen en la GPU y se vuelcan aqui al CSV usando
// la misma estructura de fila, para que el analisis sea homogeneo.
//
// Este header es solo-host (no se incluye desde codigo device).
// =============================================================================

#include <chrono>
#include <string>
#include <fstream>
#include <vector>
#include <mutex>
#include <iostream>

namespace mc {

// Cronometro de pared sencillo para el host (CPU).
class HostTimer {
public:
    void start() { t0_ = Clock::now(); }
    // Devuelve milisegundos transcurridos desde start().
    double stop_ms() const {
        auto t1 = Clock::now();
        return std::chrono::duration<double, std::milli>(t1 - t0_).count();
    }
private:
    using Clock = std::chrono::steady_clock;
    Clock::time_point t0_{};
};

// -----------------------------------------------------------------------------
// Una fila de resultados del benchmark. Los campos de GPU quedan en 0 para las
// corridas de CPU y viceversa, de modo que ambas implementaciones comparten el
// mismo formato de CSV.
// -----------------------------------------------------------------------------
struct BenchRow {
    std::string device;        // "cpu" o "gpu"
    std::string integrand;     // nombre del integrando
    int dim = 1;               // dimension
    long long N = 0;           // numero de muestras
    std::string precision;     // "float" o "double"
    double estimate = 0.0;     // estimador Monte Carlo
    double analytic = 0.0;     // valor analitico exacto
    double abs_error = 0.0;    // |estimate - analytic|
    double rel_error = 0.0;    // abs_error / |analytic|
    // Desglose de tiempos (ms):
    double time_compute_ms = 0.0;   // generacion + evaluacion + reduccion
    double time_h2d_ms = 0.0;       // transferencia host->device (solo GPU)
    double time_d2h_ms = 0.0;       // transferencia device->host (solo GPU)
    double time_total_ms = 0.0;     // tiempo total medido (lo que define el speedup)
    std::string reduction;     // "serial", "curand_kernel", "cublas", "thrust"...
    unsigned long long seed = 0;
};

// -----------------------------------------------------------------------------
// Escritor de CSV. Abre (o crea) un archivo y escribe la cabecera una vez.
// Thread-safe por si se usara desde varios hilos.
// -----------------------------------------------------------------------------
class CsvWriter {
public:
    explicit CsvWriter(const std::string& path, bool append = false)
        : path_(path) {
        bool need_header = true;
        if (append) {
            std::ifstream probe(path_);
            if (probe.good() && probe.peek() != std::ifstream::traits_type::eof())
                need_header = false;
        }
        out_.open(path_, append ? (std::ios::out | std::ios::app) : std::ios::out);
        if (!out_) {
            std::cerr << "[CsvWriter] No se pudo abrir el archivo: " << path_ << "\n";
            return;
        }
        if (need_header) write_header();
    }

    bool ok() const { return static_cast<bool>(out_); }

    void write_row(const BenchRow& r) {
        std::lock_guard<std::mutex> lock(mtx_);
        if (!out_) return;
        out_ << r.device << ','
             << r.integrand << ','
             << r.dim << ','
             << r.N << ','
             << r.precision << ','
             << fmt(r.estimate) << ','
             << fmt(r.analytic) << ','
             << fmt(r.abs_error) << ','
             << fmt(r.rel_error) << ','
             << fmt(r.time_compute_ms) << ','
             << fmt(r.time_h2d_ms) << ','
             << fmt(r.time_d2h_ms) << ','
             << fmt(r.time_total_ms) << ','
             << r.reduction << ','
             << r.seed << '\n';
        out_.flush();
    }

private:
    void write_header() {
        out_ << "device,integrand,dim,N,precision,estimate,analytic,"
                "abs_error,rel_error,time_compute_ms,time_h2d_ms,time_d2h_ms,"
                "time_total_ms,reduction,seed\n";
    }

    static std::string fmt(double v) {
        // Suficientes digitos para no perder precision en double.
        char buf[64];
        std::snprintf(buf, sizeof(buf), "%.17g", v);
        return std::string(buf);
    }

    std::string path_;
    std::ofstream out_;
    std::mutex mtx_;
};

} // namespace mc
