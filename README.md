# Running a 35B Mixture-of-Experts LLM on an 8 GB VRAM Laptop

**A measured investigation of quantization, expert placement and memory bottlenecks using Qwen3.5-35B-A3B (Q4_K_M) on an RTX 5060 Laptop GPU.**

![status](https://img.shields.io/badge/status-single--session%20measurements-blue) ![license](https://img.shields.io/badge/license-MIT-green)

## Quick start (Windows)

**Goal:** run the same model I studied (Qwen3.5-35B-A3B, Q4_K_M, 22.9 GB) on your own PC with one double-click.

### Requirements

| | Needed | Tested on |
|---|---|---|
| OS | Windows 10 (1809+) or Windows 11 | Windows 11 |
| Free disk space | 30 GB | NVMe SSD |
| RAM | 24 GB recommended | 24 GB |
| GPU | NVIDIA GPU with 8 GB VRAM recommended | RTX 5060 Laptop, 8 GB |
| Internet | for the 22.9 GB download | |

Less RAM or VRAM may work but will be slower, or the model may refuse to load. Only the hardware in the right-hand column has been tested.

### Steps

1. **Download:** on GitHub click **Code → Download ZIP** (or download the release ZIP) and extract it.
2. **Double-click `Run-Setup.bat`.** It will:
   - check your RAM, GPU and free disk space,
   - install [Magnitude](https://docs.magnitude.dev/installation/windows.md) with its official installer (it asks first),
   - download the model (22.9 GB, can take a long time),
   - set an 8K context window and load the model.
3. **Chat:** open the Magnitude app and start a new chat, or double-click `Run-Chat-Test.bat` to send one test prompt from PowerShell.

The batch files start PowerShell with `-ExecutionPolicy Bypass` for that single run only; your system policy is not changed. Read the scripts in `scripts/` before running them if you want to see exactly what they do.

### What is in the folder

| File | Purpose |
|---|---|
| `Run-Setup.bat` | One-click setup (calls `scripts\setup.ps1`) |
| `Run-Chat-Test.bat` | Sends one test prompt through Magnitude's local API |
| `scripts/check-system.ps1` | Reports RAM, GPU, driver and disk space |
| `scripts/setup.ps1` | Install, download, set context, load (`-Context 4k`, `-NoLoad`, `-Yes` options) |
| `scripts/run-model.ps1` / `stop-model.ps1` | Load or unload the model |
| `scripts/test-chat.ps1` | One prompt to the local API |
| `scripts/log-metrics.ps1` | Logs GPU, RAM and disk activity to `logs/*.csv` |
| `scripts/benchmark.ps1` | Runs the 13 study prompts and saves timings and answers to `results/` |
| `prompts/prompts.txt` | The 13 prompts used in section 8.3 |

### Reproduce the measurements

Open two PowerShell windows in the extracted folder:

```powershell
# window 1: record hardware activity for 5 minutes
.\scripts\log-metrics.ps1 -Seconds 300

# window 2: run the prompts
.\scripts\benchmark.ps1 -Runs 3
```

`benchmark.ps1` reports **end-to-end** speed (request to full answer, including model "thinking"). That is not the same as the Prefill and Decode figures shown in the Magnitude app, so compare like with like.

### Troubleshooting

| Problem | What to try |
|---|---|
| "Not enough GPU memory right now" | Close browsers and game launchers, restart the PC, plug in the charger, then run `.\scripts\setup.ps1 -Context 4k`. |
| `magnitude` is not recognized | Close the window, open a new one, and run `Run-Setup.bat` again. |
| Download is slow or stops | Run `Run-Setup.bat` again; it checks the model's status first. |
| Very slow replies | Expected when RAM is nearly full (section 8.2). Close other apps. |
| API test cannot connect | Open the Magnitude app, or run `.\scripts\run-model.ps1`. |

### Status of the automation

The scripts were written from Magnitude's published documentation and from the commands used in this study. They were syntax-checked and tested against a simulated Magnitude, but a complete run on a clean machine is still to be confirmed. If something fails, please open an issue and include the script output.

---

## 1. Overview

This project documents how a **35-billion-parameter** language model runs on a laptop with only **8 GB of dedicated GPU memory**, where the model files alone (22.9 GB) are almost three times larger than the GPU's memory.

It records:

- where the model's weights physically live (VRAM, system RAM, SSD),
- what the hardware does during generation (GPU, RAM, disk, power, temperature),
- how fast the model generates text, and
- how well it answers a small set of reasoning, maths and coding prompts.

All numbers in this README come from screenshots and logs captured on the machine described below. Where something was **not** measured, the text says so.

## 2. Problem statement

A 35B model at 4-bit needs roughly 20+ GB just to store its weights. An 8 GB GPU cannot hold that. The questions are:

1. How can such a model run at all on this laptop?
2. Which resource limits its speed?
3. Is the output good enough to be useful?

## 3. Hardware and software

| Component | Detail |
|---|---|
| Laptop | HP OMEN Gaming Laptop 16-am0xxx |
| CPU | Intel Core i7-14650HX |
| GPU | NVIDIA GeForce RTX 5060 Laptop GPU, 8 GB dedicated (8,151 MiB reported by `nvidia-smi`; 7.7 GB reported by Magnitude) |
| Integrated GPU | Intel UHD Graphics |
| RAM | 24 GB DDR5 (23.6 GB usable per Task Manager) |
| Storage | NVMe SSD |
| OS | Windows 11 |
| NVIDIA driver | 621.24 (CUDA 13.5), WDDM driver model |
| Inference app | Magnitude 0.3.47 (CLI and desktop app) |
| Monitoring | `nvidia-smi`, Windows Task Manager |

## 4. Model

| Property | Value |
|---|---|
| Model | Qwen3.5 35B A3B (Alibaba, Apache-2.0) |
| Format | GGUF |
| Quantization | 4-bit, `Q4_K_M` (unsloth) |
| File size | 22.9 GB |
| Source | `unsloth/Qwen3.5-35B-A3B-GGUF` on Hugging Face |
| Model ID in Magnitude | `hf:unsloth/Qwen3.5-35B-A3B-GGUF/Qwen3.5-35B-A3B-Q4_K_M.gguf` |
| Context window used | 8K tokens (of 256K supported) |
| Reasoning setting | High |

## 5. How a 35B model fits on an 8 GB GPU

### 5.1 Total parameters vs active parameters

Qwen3.5-35B-A3B is a **Mixture-of-Experts (MoE)** model. The name means about **35B parameters stored in total** and about **3B active per token**.

In a dense model, every weight is used for every token. In an MoE layer, a small router network picks a few "expert" sub-networks for each token, and the others are not used for that token. So:

- **Storage** is set by the total (35B) and determines how much memory the file needs.
- **Work per token** is set by the active parameters (~3B) and determines how much data must be read to produce each token.

That is why a model whose file is far bigger than VRAM can still generate at a usable speed: only a small fraction of its weights are touched per token.

### 5.2 Quantization

Quantization stores each weight with fewer bits. Weight memory is approximately parameters × bits per weight ÷ 8.

| Format | Approx. bits per weight | 35B model (theoretical) |
|---|---|---|
| FP16 | 16 | ~70 GB |
| 8-bit | ~8.5 | ~37 GB |
| 4-bit (Q4_K_M) | ~5 (effective) | **22.9 GB (measured file size)** |
| 2-bit (IQ2_XXS) | ~2.5 | 10.7 GB (listed in Magnitude) |

The theoretical rows are estimates. The 22.9 GB figure is the real file and works out to roughly 5 bits per weight, because "K-quant" formats use more bits for the most sensitive tensors.

Runtime memory is larger than file size, because the runtime also needs a KV cache, compute buffers and overhead.

### 5.3 Where the weights actually live

Magnitude's own placement report for this model on this laptop (8K context):

| Location | Amount | Share of 22.9 GB |
|---|---|---|
| Held in GPU (VRAM) | 7.2 GB | ~31% |
| Held in system RAM | 10.5 GB | ~46% |
| Streamed from SSD | 4.71 GB | ~21% |
| Lookup table on SSD | 505 MB | ~2% |
| **Total** | **~22.9 GB** | 100% |

So the model is spread across **all three levels** of the memory hierarchy:

```
SSD   (slowest, largest)   4.71 GB streamed + 505 MB lookup table
RAM   (24 GB)              10.5 GB held
VRAM  (8 GB, fastest)      7.2 GB held
```

Placement is chosen automatically by Magnitude. Its documentation and issue tracker describe MoE models as streaming experts across VRAM, system RAM and SSD. The exact internal mechanism (for example whether expert weights are transferred to the GPU or computed on the CPU) was **not verified** in this project.

### 5.4 Context length and the KV cache

Magnitude's context dialog showed almost no memory cost for longer context on this model:

| Context | Memory estimate | Estimated speed (Magnitude) |
|---|---|---|
| 4K | 8.87 GB | ~24 tok/s |
| 8K (used) | 8.89 GB | ~24 tok/s |
| 16K | 8.94 GB | ~24 tok/s |
| 32K | 8.96 GB | ~23 tok/s |

Going from 4K to 32K adds only about 0.1 GB. A likely explanation, **not verified for this file**, is that this model family uses a hybrid design in which most layers do not keep a growing KV cache. This could be checked in the model's `config.json`.

The weight placement (7.2 / 10.5 / 4.71 GB) was the same at every context size shown, so context length does not remove the SSD streaming.

## 6. Setup and reproduction

The scripts in `scripts/` automate steps 6.1 to 6.3 (see Quick start). The manual commands are listed here for reference.

### 6.1 Install and update Magnitude

```powershell
magnitude update
magnitude --help
```

### 6.2 Find and download the model

```powershell
magnitude models search "Qwen3.5-35B-A3B"
magnitude models show unsloth/Qwen3.5-35B-A3B-GGUF
magnitude models pull unsloth/Qwen3.5-35B-A3B-GGUF:Q4_K_M
```

The download is about 22.9 GB. Keep the laptop plugged in and awake.

### 6.3 Load and configure

```powershell
$id = "hf:unsloth/Qwen3.5-35B-A3B-GGUF/Qwen3.5-35B-A3B-Q4_K_M.gguf"
magnitude models show $id
magnitude models context $id 8k
magnitude models load $id
```

The model can also be loaded from the **Models** page of the Magnitude desktop app. Then open a new chat, set **Full access** to read-only, and start prompting.

### 6.4 Before measuring

- Plug in the charger and use the performance power mode.
- Close browsers and launchers. (In the measured session, the Epic Games Launcher appeared in the GPU process list.)
- Keep RAM as free as possible; RAM was at 91–96% during generation.

### 6.5 Logging commands

Run during one full generation, in two PowerShell windows:

```powershell
nvidia-smi --query-gpu=timestamp,memory.used,utilization.gpu,temperature.gpu,power.draw --format=csv -l 2 > gpu_log.csv
```

```powershell
Get-Counter '\PhysicalDisk(_Total)\Disk Read Bytes/sec','\Memory\Available MBytes' -SampleInterval 2 -Continuous
```

## 7. Methodology

- **Session:** one continuous chat session, 11 responses, High reasoning, 8K context.
- **Speed:** prefill and decode tokens/s as displayed by Magnitude under each reply.
- **Hardware:** `nvidia-smi` and Task Manager screenshots captured while the model was generating.
- **Quality:** 13 prompts covering writing, reasoning, logic puzzles, maths and coding, graded by hand for correctness.

## 8. Results

### 8.1 Generation speed (11 responses, one session)

| Metric | Result |
|---|---|
| Decode speed (tokens/s) | range 7–15, median 10, mean ≈ 10.1 |
| Prefill speed (tokens/s) | range 38–378 |
| Magnitude's estimate for this setup | ~24 tok/s |

Measured decode speed was **well below Magnitude's estimate**. Prefill varied widely, likely because prompts were short and different in length. No repeated trials were run, so these figures describe this session only.

### 8.2 Hardware behaviour during generation

Three `nvidia-smi` snapshots taken during generation:

| Time | VRAM used | GPU utilization | Temperature | Power |
|---|---|---|---|---|
| 14:57:01 | 5,752 MiB / 8,151 MiB | 99% | 61 °C | 46 W / 67 W |
| 14:57:27 | 5,752 MiB / 8,151 MiB | 92% | 66 °C | 48 W / 67 W |
| 14:57:57 | 5,761 MiB / 8,151 MiB | 94% | 70 °C | 48 W / 68 W |

Task Manager during the same period:

| Metric | Observed |
|---|---|
| GPU 3D utilization | 86–94% in some snapshots, 28% in another |
| Dedicated GPU memory | 5.6–5.9 GB of 8.0 GB |
| System RAM in use | 21.5–22.6 GB of 23.6 GB (**91–96%**) |
| SSD (NVMe) active time | 27–38% in some snapshots, **100%** in another |
| CPU | 28–41% |

The inference engine process (`magnitude-inference.exe`) appeared in the `nvidia-smi` process list.

### 8.3 Output quality (13 prompts, first attempt)

| Result | Count |
|---|---|
| Correct | 10 |
| Partly correct | 1 |
| Incorrect | 2 |

| Prompt | First attempt |
|---|---|
| Explain AI to a 10-year-old in three sentences | Correct |
| Five differences between AI and machine learning | Correct |
| Letters in MISSISSIPPI | Correct (11) |
| Prime-number function with edge cases | Correct |
| 17 sheep, all but 9 die | Correct (9) |
| Bat and ball (₹110) | Correct (₹5) |
| Three switches and a bulb | Correct |
| Five machines, five products | Correct (5 minutes) |
| Clock angle at 3:15 | Correct (7.5°) |
| Eight employees, unique pairs | Correct (28) |
| Find the bug in a factorial function | Partly correct: identified the real bug but also invented a second, non-existent bug |
| Introduce yourself in exactly 20 words | Incorrect: 21 words |
| 12-ball puzzle in three weighings | Incorrect: one branch (right side heavier) had its outcomes swapped |

After one round of feedback, the model corrected both the 12-ball branch and the factorial answer. Both corrected answers were checked by hand.

## 9. Observations

1. **The model runs entirely locally** on an 8 GB GPU, with about 31% of its weights in VRAM.
2. **The GPU was busy for most of the time** (86–99% utilization in several snapshots), and the inference process was confirmed on the RTX 5060.
3. **Memory pressure was high.** RAM sat at 91–96%, which leaves little headroom for Windows and other applications.
4. **The SSD can become the bottleneck.** In one snapshot the NVMe was at 100% while GPU utilization dropped to 28%, consistent with the 4.71 GB of weights that stream from the SSD. This is based on a small number of snapshots and has not been confirmed with a full time series.
5. **Measured speed (~10 tok/s) was about 40% of Magnitude's estimate (~24 tok/s).** Memory pressure and SSD streaming are plausible contributors but were not isolated.
6. **Reported VRAM differs between tools.** Magnitude reports 7.2 GB held in the GPU; `nvidia-smi` showed about 5,750 MiB (≈ 6.0 GB) used in total. The cause was not investigated.
7. **Quality is good for the size but not fully reliable.** Strict constraints (exact word count) and long branching logic caused errors, and the model once invented a bug that was not in the code.

## 10. Limitations

- Single laptop, single session, no repeated trials, so no confidence intervals.
- Speed figures come from Magnitude's on-screen readout, not an independent benchmark.
- Hardware figures are snapshots, not a continuous time series.
- Background applications (including the Epic Games Launcher) were running.
- Magnitude's internal placement strategy is not fully documented here, so statements about *how* experts are moved are not verified.
- The quality set is small (13 prompts) and hand-graded.
- No comparison with another inference engine or quantization level was run.

## 11. Future work

- Log full GPU, RAM and SSD time series for a complete generation and plot them against tokens/s.
- Measure real speed and memory at 4K, 8K and 32K context and compare with Magnitude's estimates.
- Repeat runs with background applications closed and report mean and spread.
- Compare against the same model in llama.cpp using `--cpu-moe` / `--n-cpu-moe` to examine different expert placement.
- Compare lower-bit and higher-bit quantizations of the same model for speed and quality.
- Check the model's `config.json` to confirm why context length costs so little memory.

## 12. What this project demonstrates

- Total vs active parameters in a Mixture-of-Experts model.
- How quantization and file size relate to memory.
- Memory tiers (VRAM, RAM, SSD) and why SSD streaming can limit throughput.
- Reading `nvidia-smi` and Task Manager to diagnose a bottleneck.
- Honest reporting: separating measured results from estimates and hypotheses.

## 13. Repository layout

```
├── README.md
├── LICENSE
├── .gitignore               (*.gguf, *.bin, local logs and results)
├── Run-Setup.bat
├── Run-Chat-Test.bat
├── scripts/                 (PowerShell scripts, see Quick start)
├── prompts/prompts.txt
├── evidence/                (screenshots, personal paths redacted)
├── logs/                    (output of log-metrics.ps1)
└── results/                 (output of benchmark.ps1)
```

Do **not** commit model files. The setup script downloads the model from Hugging Face through Magnitude.

## 14. References

- Magnitude: https://github.com/magnitudedev/magnitude and https://docs.magnitude.dev
- Magnitude issue #194, hybrid MoE placement discussion
- Unsloth Qwen3.5-35B-A3B GGUF: https://huggingface.co/unsloth/Qwen3.5-35B-A3B-GGUF
- Qwen: https://huggingface.co/Qwen
- llama.cpp: https://github.com/ggml-org/llama.cpp
- Shazeer et al., *Outrageously Large Neural Networks: The Sparsely-Gated Mixture-of-Experts Layer*, 2017
- Alizadeh et al., *LLM in a Flash: Efficient Large Language Model Inference with Limited Memory*, arXiv:2312.11514

## 15. License

MIT License for the code, scripts and documentation in this repository. The model is distributed separately under its own license (Apache-2.0 for Qwen3.5-35B-A3B).
