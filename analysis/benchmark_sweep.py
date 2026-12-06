#!/usr/bin/env python3
# =============================================================================
# benchmark_sweep.py
#
# Ejecuta un barrido de N en escala logaritmica para la version CPU y, si el
# binario de GPU esta disponible, tambien para la GPU. Acumula todos los
# resultados en un unico CSV (data/results.csv por defecto) que luego consume
# plot_results.py.
#
# Para cada N se corre:
#   - mc_cpu       (siempre, si existe)
#   - mc_curand    (si existe el binario; requiere GPU)
#
# El objetivo del estudio es encontrar el N a partir del cual el tiempo total
# de la GPU (computo + transferencias) es menor que el de la CPU (speedup > 1).
#
# Uso:
#   python3 analysis/benchmark_sweep.py \
#       --cpu-bin build/mc_cpu --gpu-bin build/mc_curand \
#       --integrand quarter_circle --dim 1 \
#       --nmin 1000 --nmax 100000000 --npoints 6 \
#       --seed 42 --repeats 3 --csv data/results.csv
#
# Si no se pasa --gpu-bin o el binario no existe, solo corre CPU (util en el
# sandbox / CI sin GPU).
# =============================================================================
import argparse
import os
import subprocess
import sys


def log_sweep(nmin: int, nmax: int, npoints: int):
    """Genera npoints valores de N espaciados logaritmicamente en [nmin, nmax]."""
    if npoints < 2:
        return [nmin]
    import math
    lo, hi = math.log10(nmin), math.log10(nmax)
    step = (hi - lo) / (npoints - 1)
    return [int(round(10 ** (lo + i * step))) for i in range(npoints)]


def run_one(binary, integrand, dim, N, seed, csv_path, extra=None):
    """Corre un binario una vez y deja que el propio binario anexe al CSV."""
    cmd = [
        binary,
        "--integrand", integrand,
        "--dim", str(dim),
        "--N", str(N),
        "--seed", str(seed),
        "--csv", csv_path,
        "--append",
        "--quiet",
    ]
    if extra:
        cmd += extra
    print("  $", " ".join(cmd))
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        sys.stderr.write(res.stdout)
        sys.stderr.write(res.stderr)
        raise RuntimeError(f"Fallo el comando (rc={res.returncode}): {binary}")


def main():
    ap = argparse.ArgumentParser(description="Barrido de benchmark Monte Carlo CPU vs GPU")
    ap.add_argument("--cpu-bin", default="build/mc_cpu")
    ap.add_argument("--gpu-bin", default="build/mc_curand")
    ap.add_argument("--integrand", default="quarter_circle",
                    choices=["quarter_circle", "exp_x", "sum_coords", "unit_ball"])
    ap.add_argument("--dim", type=int, default=1)
    ap.add_argument("--nmin", type=int, default=1000)
    ap.add_argument("--nmax", type=int, default=100_000_000)
    ap.add_argument("--npoints", type=int, default=6)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--repeats", type=int, default=1,
                    help="repeticiones por punto (distinta semilla) para promediar")
    ap.add_argument("--csv", default="data/results.csv")
    ap.add_argument("--rng", default="philox", choices=["philox", "xorwow"])
    ap.add_argument("--reduction", default="kernel", choices=["kernel", "cublas"])
    ap.add_argument("--fresh", action="store_true",
                    help="borrar el CSV antes de empezar")
    args = ap.parse_args()

    os.makedirs(os.path.dirname(args.csv) or ".", exist_ok=True)
    if args.fresh and os.path.exists(args.csv):
        os.remove(args.csv)
        print(f"[sweep] CSV previo eliminado: {args.csv}")

    ns = log_sweep(args.nmin, args.nmax, args.npoints)
    print(f"[sweep] N = {ns}")
    print(f"[sweep] integrand={args.integrand} dim={args.dim} "
          f"repeats={args.repeats}")

    have_cpu = os.path.exists(args.cpu_bin)
    have_gpu = os.path.exists(args.gpu_bin)
    if not have_cpu:
        print(f"[sweep] AVISO: no existe el binario CPU {args.cpu_bin}")
    if not have_gpu:
        print(f"[sweep] AVISO: no existe el binario GPU {args.gpu_bin} "
              f"(se omite GPU; normal sin CUDA)")

    for N in ns:
        for r in range(args.repeats):
            seed = args.seed + r
            print(f"[sweep] N={N} repeticion={r+1}/{args.repeats} seed={seed}")
            if have_cpu:
                run_one(args.cpu_bin, args.integrand, args.dim, N, seed, args.csv)
            if have_gpu:
                run_one(args.gpu_bin, args.integrand, args.dim, N, seed, args.csv,
                        extra=["--rng", args.rng, "--reduction", args.reduction])

    print(f"[sweep] Listo. Resultados en: {args.csv}")


if __name__ == "__main__":
    main()
