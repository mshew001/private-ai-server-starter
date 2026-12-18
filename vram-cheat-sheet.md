# VRAM and concurrency cheat sheet

*By Minda Shewangizaw. Estimates from public model specs; check against `nvidia-smi` on your own machine.*

## The formula

```
GPU memory needed = weights + KV cache x concurrent requests + 1 to 2 GB overhead
```

## Weights

```
weights (GB) = parameters (billions) x bytes per parameter
```

| Format | Bytes per parameter |
|---|---|
| FP16 / BF16 | 2.0 |
| FP8 | 1.0 |
| Q8_0 | about 1.06 |
| Q4_K_M | about 0.6 |

| Model | FP16 / BF16 | Q8_0 | Q4_K_M |
|---|---|---|---|
| Llama 3.1 8B | 16.1 GB | 8.5 GB | 4.8 GB |
| Qwen2.5 14B | 29.6 GB | 15.7 GB | 8.9 GB |
| Qwen2.5 32B | 65.6 GB | 34.8 GB | 19.7 GB |
| Llama 3.3 70B | 141 GB | 75 GB | 42 GB |

## KV cache (FP16)

```
KV bytes per token = 2 x layers x KV heads x head dimension x bytes per element
```

| Model | Per token | One 8k context | 8 concurrent x 8k |
|---|---|---|---|
| Llama 3.1 8B | 128 KiB | 1.0 GiB | 8 GiB |
| Qwen2.5 14B | 192 KiB | 1.5 GiB | 12 GiB |
| Qwen2.5 32B | 256 KiB | 2.0 GiB | 16 GiB |
| Llama 3.3 70B | 320 KiB | 2.5 GiB | 20 GiB |

Context length scales this linearly: 32k needs 4 times the KV cache of 8k. FP8 or Q8 KV cache roughly halves it.

## People vs concurrent requests

Most people aren't generating at the same moment. A rough planning guess is 1 in 4 or 5 people at peak:

| Team size | Peak concurrent requests (guess) |
|---|---|
| 5 | 2 to 3 |
| 20 | 5 to 8 |
| 50 | 12 to 20 |

Batch scripts can add more load than the people chatting.

## Quick picks

| GPU memory | Fits comfortably |
|---|---|
| 24 GB | 8B FP16, 14B Q4/Q8, 32B Q4 with short context |
| 48 GB | 32B Q4/Q8 with room for several users |
| 80 GB | 70B Q4, 32B FP16 |
| 2 x 80 GB | 70B FP16 with room for many users |

## Check on the machine

```bash
nvidia-smi --query-gpu=memory.used,memory.total --format=csv
ollama ps      # look for a CPU/GPU split, which means part of the model is on the CPU
```
