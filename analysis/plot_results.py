#!/usr/bin/env python3
# =============================================================================
# plot_results.py
#
# Lee el CSV producido por los binarios (mc_cpu / mc_curand) via
# benchmark_sweep.py y genera dos graficas:
#   1. Tiempo total vs N (CPU y GPU), escala log-log, marcando el umbral de
#      speedup (el N donde las curvas se cruzan).
#   2. Error absoluto vs N (escala log-log), contrastado con la recta de
#      referencia ~ N^(-1/2) (convergencia teorica de Monte Carlo).
#
# Ademas imprime por consola el umbral de N estimado (primer N donde el tiempo
# de GPU < tiempo de CPU) y una tabla resumen.
#
# Uso:
#   python3 analysis/plot_results.py --csv data/results.csv \
#       --integrand quarter_circle --dim 1 --outdir data
#
# Dependencias: pandas, matplotlib, numpy (ver requirements en README/Docker).
# =============================================================================
import argparse
import os
import sys

try:
    import numpy as np
    import pandas as pd
    import matplotlib
    matplotlib.use("Agg")  # backend sin pantalla (para Docker/CI)
    import matplotlib.pyplot as plt
except ImportError as e:
    sys.stderr.write(
        "Faltan dependencias de Python. Instala con:\n"
        "  pip install numpy pandas matplotlib\n"
        f"Detalle: {e}\n")
    sys.exit(1)


def mean_by_N(df):
    """Promedia repeticiones (mismo device/N) y devuelve ordenado por N."""
    g = (df.groupby("N")
           .agg(time_total_ms=("time_total_ms", "mean"),
                time_compute_ms=("time_compute_ms", "mean"),
                time_h2d_ms=("time_h2d_ms", "mean"),
                time_d2h_ms=("time_d2h_ms", "mean"),
                abs_error=("abs_error", "mean"),
                estimate=("estimate", "mean"),
                analytic=("analytic", "first"))
           .reset_index()
           .sort_values("N"))
    return g


def find_threshold(cpu, gpu):
    """Primer N donde el tiempo de GPU es menor que el de CPU."""
    merged = pd.merge(cpu[["N", "time_total_ms"]],
                      gpu[["N", "time_total_ms"]],
                      on="N", suffixes=("_cpu", "_gpu"))
    merged = merged.sort_values("N")
    faster = merged[merged["time_total_ms_gpu"] < merged["time_total_ms_cpu"]]
    if faster.empty:
        return None, merged
    return int(faster.iloc[0]["N"]), merged


def main():
    ap = argparse.ArgumentParser(description="Graficas de resultados Monte Carlo")
    ap.add_argument("--csv", default="data/results.csv")
    ap.add_argument("--integrand", default=None,
                    help="filtrar por integrando (por defecto, el primero del CSV)")
    ap.add_argument("--dim", type=int, default=None)
    ap.add_argument("--outdir", default="data")
    args = ap.parse_args()

    if not os.path.exists(args.csv):
        sys.stderr.write(f"No existe el CSV: {args.csv}\n")
        sys.exit(1)

    df = pd.read_csv(args.csv)
    if df.empty:
        sys.stderr.write("El CSV esta vacio.\n")
        sys.exit(1)

    # Filtro por integrando / dim.
    integ = args.integrand or df["integrand"].iloc[0]
    df = df[df["integrand"] == integ]
    if args.dim is not None:
        df = df[df["dim"] == args.dim]
    if df.empty:
        sys.stderr.write(f"No hay filas para integrand={integ} dim={args.dim}\n")
        sys.exit(1)

    dim = int(df["dim"].iloc[0])
    os.makedirs(args.outdir, exist_ok=True)

    cpu = mean_by_N(df[df["device"] == "cpu"]) if (df["device"] == "cpu").any() else None
    gpu = mean_by_N(df[df["device"] == "gpu"]) if (df["device"] == "gpu").any() else None

    # ---------------- Grafica 1: tiempo vs N ----------------
    plt.figure(figsize=(7, 5))
    if cpu is not None:
        plt.loglog(cpu["N"], cpu["time_total_ms"], "o-", label="CPU (<random>)")
    if gpu is not None:
        plt.loglog(gpu["N"], gpu["time_total_ms"], "s-", label="GPU (CUDA/cuRAND, total)")
        plt.loglog(gpu["N"], gpu["time_compute_ms"], "^--", alpha=0.6,
                   label="GPU solo computo")

    threshold = None
    if cpu is not None and gpu is not None:
        threshold, merged = find_threshold(cpu, gpu)
        if threshold is not None:
            plt.axvline(threshold, color="gray", ls=":",
                        label=f"umbral speedup N≈{threshold:.0e}")

    plt.xlabel("N (numero de muestras)")
    plt.ylabel("tiempo total (ms)")
    plt.title(f"Tiempo vs N  —  {integ} (dim={dim})")
    plt.grid(True, which="both", ls=":", alpha=0.5)
    plt.legend()
    f1 = os.path.join(args.outdir, f"time_vs_N_{integ}_d{dim}.png")
    plt.tight_layout()
    plt.savefig(f1, dpi=130)
    print(f"[plot] guardado: {f1}")

    # ---------------- Grafica 2: error vs N ----------------
    plt.figure(figsize=(7, 5))
    ref_src = cpu if cpu is not None else gpu
    if cpu is not None:
        plt.loglog(cpu["N"], cpu["abs_error"], "o-", label="CPU error abs.")
    if gpu is not None:
        plt.loglog(gpu["N"], gpu["abs_error"], "s-", label="GPU error abs.")
    # Recta de referencia ~ N^(-1/2), anclada al primer punto disponible.
    if ref_src is not None and len(ref_src) > 0:
        N0 = ref_src["N"].iloc[0]
        e0 = ref_src["abs_error"].iloc[0]
        Ns = np.array(sorted(ref_src["N"].values), dtype=float)
        ref = e0 * np.sqrt(N0 / Ns)
        plt.loglog(Ns, ref, "k--", alpha=0.7, label=r"referencia $\sim N^{-1/2}$")

    plt.xlabel("N (numero de muestras)")
    plt.ylabel("error absoluto |estimado - analitico|")
    plt.title(f"Convergencia del error  —  {integ} (dim={dim})")
    plt.grid(True, which="both", ls=":", alpha=0.5)
    plt.legend()
    f2 = os.path.join(args.outdir, f"error_vs_N_{integ}_d{dim}.png")
    plt.tight_layout()
    plt.savefig(f2, dpi=130)
    print(f"[plot] guardado: {f2}")

    # ---------------- Resumen por consola ----------------
    print("\n==== RESUMEN ====")
    print(f"Integrando: {integ} (dim={dim})")
    if threshold is not None:
        print(f"Umbral de speedup: la GPU supera a la CPU a partir de N ≈ {threshold:,}")
    elif cpu is not None and gpu is not None:
        print("La GPU no supero a la CPU en el rango de N probado "
              "(prueba con N mayores).")
    else:
        print("Solo hay datos de un dispositivo; no se puede calcular el umbral.")


if __name__ == "__main__":
    main()
