// =============================================================================
// mc_cpu.cpp
//
// Implementacion secuencial (CPU) de la integracion numerica por Monte Carlo
// usando <random> de C++23. Sirve como linea base (baseline) para contrastar
// desempeno y precision frente a la version en GPU (CUDA/cuRAND).
//
// Estimador: para un integrando f sobre el hipercubo [0,1]^d,
//     I ~ (1/N) * sum_{i=1}^{N} f(x_i),  con x_i ~ Uniforme([0,1]^d).
//
// Mide el tiempo total de generacion + evaluacion + reduccion (acumulacion),
// que es lo comparable contra el tiempo total de la GPU.
//
// Uso:
//   mc_cpu --integrand quarter_circle --dim 1 --N 1000000 --seed 42
//          --csv data/results.csv [--append]
//
// Barrido de N en escala logaritmica: se invoca una vez por cada N desde el
// script de benchmark (analysis/benchmark_sweep.py) o con --nmin/--nmax/--npoints.
//
// Correctitud: compilar ademas con -fsanitize=address,undefined (ver CMake,
// target mc_cpu_asan) para verificar ausencia de UB y errores de memoria.
// =============================================================================

#include "../common/integrands.hpp"
#include "../common/timer_csv.hpp"

#include <random>
#include <string>
#include <string_view>
#include <vector>
#include <cmath>
#include <cstdlib>
#include <cstdint>
#include <iostream>
#include <optional>

namespace {

struct Config {
    mc::Integrand integrand = mc::Integrand::QuarterCircle;
    int dim = 1;
    long long N = 1'000'000;
    unsigned long long seed = 42ULL;
    std::string csv_path = "data/results.csv";
    bool append = true;
    bool quiet = false;
};

[[noreturn]] void usage_and_exit(const char* prog, int code) {
    std::cerr <<
        "Uso: " << prog << " [opciones]\n"
        "  --integrand <quarter_circle|exp_x|sum_coords|unit_ball>\n"
        "  --dim <int>        (solo aplica a integrandos multidimensionales)\n"
        "  --N <long long>    numero de muestras\n"
        "  --seed <uint64>    semilla del generador\n"
        "  --csv <ruta>       archivo CSV de salida\n"
        "  --append           anexar al CSV en vez de sobrescribir\n"
        "  --no-append        sobrescribir el CSV\n"
        "  --quiet            no imprimir resumen por stdout\n"
        "  --help             mostrar esta ayuda\n";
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
    return cfg;
}

} // namespace

int main(int argc, char** argv) {
    const Config cfg = parse_args(argc, argv);

    const int dim = mc::integrand_dim(cfg.integrand, cfg.dim);
    const double analytic = mc::analytic_value(cfg.integrand, dim);

    // Generador Mersenne Twister de 64 bits y distribucion uniforme [0,1).
    std::mt19937_64 rng(cfg.seed);
    std::uniform_real_distribution<mc::Real> unif(static_cast<mc::Real>(0),
                                                  static_cast<mc::Real>(1));

    std::vector<mc::Real> point(static_cast<std::size_t>(dim),
                                static_cast<mc::Real>(0));

    // Acumulamos en double aunque Real sea float, para medir el estimador con
    // la menor perdida de precision posible en la suma (ver nota en README).
    double sum = 0.0;

    mc::HostTimer timer;
    timer.start();
    for (long long i = 0; i < cfg.N; ++i) {
        for (int d = 0; d < dim; ++d) point[static_cast<std::size_t>(d)] = unif(rng);
        sum += static_cast<double>(mc::eval_integrand(cfg.integrand, point.data(), dim));
    }
    const double estimate = sum / static_cast<double>(cfg.N);
    const double total_ms = timer.stop_ms();

    const double abs_err = std::fabs(estimate - analytic);
    const double rel_err = (analytic != 0.0) ? abs_err / std::fabs(analytic) : abs_err;

    // Escritura de resultados al CSV.
    mc::CsvWriter writer(cfg.csv_path, cfg.append);
    if (!writer.ok()) {
        std::cerr << "[mc_cpu] Advertencia: no se pudo escribir el CSV.\n";
    } else {
        mc::BenchRow row;
        row.device = "cpu";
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
        row.time_compute_ms = total_ms; // en CPU todo es "computo"
        row.time_total_ms = total_ms;
        row.reduction = "serial";
        row.seed = cfg.seed;
        writer.write_row(row);
    }

    if (!cfg.quiet) {
        std::cout.setf(std::ios::fixed);
        std::cout.precision(10);
        std::cout << "[CPU] integrand=" << mc::integrand_name(cfg.integrand)
                  << " dim=" << dim
                  << " N=" << cfg.N
                  << "\n      estimate=" << estimate
                  << " analytic=" << analytic
                  << "\n      abs_err=" << abs_err
                  << " rel_err=" << rel_err
                  << "\n      time_total=" << total_ms << " ms\n";
    }

    return 0;
}
