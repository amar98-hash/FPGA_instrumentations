#!/usr/bin/env python3

import subprocess
import sys

import matplotlib
#matplotlib.use("Agg")
import matplotlib.pyplot as plt


def run(cmd):
    try:
        return subprocess.check_output(
            cmd,
            text=True,
            stderr=subprocess.STDOUT
        )
    except subprocess.CalledProcessError as exc:
        raise RuntimeError(exc.output or str(exc)) from exc


def load_data(path):
    rows = []

    with open(path, "r", encoding="utf-8") as fh:
        for line_number, line in enumerate(fh, start=1):
            line = line.strip()

            # Ignore blank lines and comment/header lines.
            if not line or line.startswith("#"):
                continue

            parts = line.split()

            try:
                # New five-column format:
                # capture unix_time elapsed_s trigger_count peak_adc
                if len(parts) >= 5:
                    capture = int(parts[0])
                    time_value = float(parts[2])
                    trigger_count = int(parts[3])
                    peak_value = int(parts[4])

                # Older three-column format:
                # capture trigger_count peak_adc
                elif len(parts) >= 3:
                    capture = int(parts[0])
                    trigger_count = int(parts[1])
                    peak_value = int(parts[2])

                    # Use capture number as the x-axis.
                    time_value = float(capture)

                else:
                    continue

                rows.append(
                    (capture, time_value, trigger_count, peak_value)
                )

            except ValueError:
                print(
                    f"Warning: skipping invalid line {line_number}: {line}",
                    file=sys.stderr
                )

    return rows


def plot_data(rows, output_path):
    if not rows:
        raise RuntimeError("No valid data rows found")

    x_values = [row[1] for row in rows]
    y_values = [row[3] for row in rows]

    fig, ax = plt.subplots(figsize=(8, 5))

    ax.scatter(
        x_values,
        y_values,
        marker="."
    )

    ax.set_xlabel("Elapsed time [s]")
    ax.set_ylabel("Peak ADC count")
    ax.set_title("Peak vs time")
    ax.grid(True, alpha=0.3)
    ax.set_ylim(-100, 3000)
    ax.set_xlim(0, 450)
    plt.show()

    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    
    plt.close(fig)
    plt.show()       # Opens the interactive plot window


def main():
    host = "root@rp-f0766b"
    remote_path = "~/data.dat"
    local_path = "data.dat"
    output_path = "trigger_plot.png"

    # Running:
    #   python trigger_plot.py off
    # skips SCP and uses the existing local data.dat file.
    offline_mode = (
        len(sys.argv) >= 2 and
        sys.argv[1].lower() == "off"
    )

    if offline_mode:
        print(f"Offline mode: using local file {local_path}")

    else:
        print(f"Copying {remote_path} from {host}...")

        scp_cmd = [
            "scp",
            "-P",
            "22",
            f"{host}:{remote_path}",
            local_path
        ]

        try:
            run(scp_cmd)
        except RuntimeError as exc:
            print(
                f"Failed to copy data file: {exc}",
                file=sys.stderr
            )
            sys.exit(1)

    try:
        rows = load_data(local_path)
        print(f"Loaded {len(rows)} rows from {local_path}")

        plot_data(rows, output_path)
        print(f"Saved plot to {output_path}")

    except (OSError, RuntimeError) as exc:
        print(f"Failed to plot data: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()