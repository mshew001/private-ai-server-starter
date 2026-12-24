# private-ai-server-starter

A small, free starting point for running a private AI chat server on your own NVIDIA GPU: Ollama for the models and Open WebUI for the chat, both in Docker Compose, with the web UI bound to localhost only. It also has a preflight script that checks your GPU, driver, Docker setup and disk, and a one-page cheat sheet for estimating VRAM and concurrency.

![Private AI Server Starter terminal demo](assets/demo.gif)

By Minda Shewangizaw. Generic setup based on the public Ollama, Open WebUI, Docker Compose and NVIDIA Container Toolkit documentation.

> Note: the Compose file was checked with `docker compose config` and the script with shellcheck and mock commands, on a machine without an NVIDIA GPU. It hasn't been run on real GPU hardware yet, so try it on a test machine first.

## What you need

- Linux with an NVIDIA GPU and driver (`nvidia-smi` works)
- Docker Engine with the Compose plugin
- NVIDIA Container Toolkit, so containers can use the GPU

## Quickstart

```bash
git clone https://github.com/mshew001/private-ai-server-starter.git
cd private-ai-server-starter

chmod +x preflight-check.sh
./preflight-check.sh

cp .env.example .env
sed -i "s/change-me/$(openssl rand -hex 32)/" .env

docker compose up -d
docker compose exec ollama ollama pull llama3.1:8b
```

Open http://localhost:3000 and create your account. The first account becomes the admin. After that, turn off sign-ups in the admin settings unless you want others to register.

## Reaching it from another computer

The web UI only listens on 127.0.0.1, so it isn't exposed to your network by accident. From your laptop, use an SSH tunnel:

```bash
ssh -L 3000:127.0.0.1:3000 user@gpu-server
```

Then open http://localhost:3000 on the laptop. A VPN like Tailscale or WireGuard on the server works too, if you change the port binding to the VPN address.

## Preflight check

```bash
./preflight-check.sh
./preflight-check.sh --min-vram-gb 24 --port 3000
```

It prints a PASS/WARN/FAIL table for the driver, GPU memory, Docker and Compose, the NVIDIA Container Toolkit (including a container test that uses the GPU), disk space, RAM and ports. Exit codes: 0 = pass, 1 = warnings, 2 = failures, 3 = usage error.

## VRAM cheat sheet

[vram-cheat-sheet.md](vram-cheat-sheet.md) has the weight and KV cache formulas, tables for popular models, and quick picks by GPU size.

## Going further: teams, HTTPS, API keys and monitoring

This starter is fine for one person or a few people on one machine. For a team, the **Private Team AI Server Kit** adds:

- LiteLLM Proxy in front of the models: one OpenAI-compatible API, separate keys per team or app, rate and spend limits, model routing
- Caddy reverse proxy with HTTPS, using Caddy's internal CA for LAN or VPN, or Let's Encrypt for a public domain
- Optional vLLM profile for higher throughput and multi-GPU serving
- Optional monitoring profile: Prometheus, Grafana dashboard, DCGM Exporter, Node Exporter, and alert rules for vLLM, GPUs, disk and memory
- Scripts for preflight checks, backups with retention, safe restores with `--dry-run`, and an end-to-end smoke test
- systemd units for starting the stack at boot and nightly backups
- Three guides (Markdown and PDF): hardware and VRAM sizing, deployment and security, operations, backup and upgrades

→ [Private Team AI Server Kit](https://mshew001.gumroad.com/l/xacyns)

## License

MIT. See [LICENSE](LICENSE). NVIDIA and CUDA are trademarks of NVIDIA Corporation. This project is independent and not affiliated with NVIDIA, Ollama or Open WebUI.

## More Free HPC & AI Infra Starters

Other free HPC and AI infra starters from me on GitHub:
- [slurm-docker-practice-lab](https://github.com/mshew001/slurm-docker-practice-lab): 3-node Slurm 24.11 cluster in Docker Compose for your laptop
- [hpc-ai-infra-interview-prep](https://github.com/mshew001/hpc-ai-infra-interview-prep): 25 HPC, Slurm and GPU interview questions with full answers
- [gpu-cluster-health-check](https://github.com/mshew001/gpu-cluster-health-check): GPU node quick check, top-10 Xid cheat sheet and starter Prometheus alerts
All four full kits are in the [Complete HPC, GPU & Private AI Infrastructure Bundle](https://mshew001.gumroad.com/l/vilpea) for $89 ($136 if bought separately).

Want all four starters in one place offline? The free [HPC, GPU & AI Infra Quick-Reference Starter Pack ($0)](https://mshew001.gumroad.com/l/hpc-gpu-starter-pack) bundles the reference sheets from all four repos into a 17-page PDF handbook, along with the scripts.
